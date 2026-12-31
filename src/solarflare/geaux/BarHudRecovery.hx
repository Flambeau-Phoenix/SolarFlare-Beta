package solarflare.geaux;

private class BarEdge {
	public final node:Dynamic;
	public final parent:BarEdge;
	public final field:String;
	public final index:Int;
	public final depth:Int;
	public var checked = false;

	public function new(node:Dynamic, parent:BarEdge, field:String, index:Int) {
		this.node = node;
		this.parent = parent;
		this.field = field;
		this.index = index;
		depth = parent == null ? 0 : parent.depth + 1;
	}
}

/** Read-only preflight for the periodic HUD scan. Keep live skill/slot
 * resolution in the final pass, so no consumer sees a half-built bar. */
class BarHudRecovery {
	public var nodes(default,null) = 0;
	public var generic(default,null) = 0;
	public final candidates:Array<Dynamic> = [];
	public final roots:Array<Dynamic>;
	public final started:Float;
	public var complete(default,null) = false;
	final seen = new haxe.ds.ObjectMap<Dynamic,Bool>();
	final pending:Array<BarEdge> = [];
	final paths:Array<BarEdge> = [];

	public function new(roots:Array<Dynamic>, now:Float) {
		this.roots = roots.copy();
		started = now;
		for (i in 0...roots.length) push(roots[roots.length-1-i],null,null,-1);
	}

	public function sameRoots(current:Array<Dynamic>):Bool {
		if (current == null || current.length != roots.length) return false;
		for (i in 0...roots.length) if (roots[i] != current[i]) return false;
		return true;
	}

	// Recheck every candidate's path once immediately before consuming it.
	// A detached widget or reordered list falls back to full live discovery.
	public function usable(current:Array<Dynamic>, field:(Dynamic,String)->Dynamic, children:Dynamic->Dynamic,
			at:(Dynamic,Int)->Dynamic):Bool {
		if (!complete || !sameRoots(current)) return false;
		try {
			for (path in paths) {
				var edge = path;
				while (edge.parent != null && !edge.checked) {
					var parent = edge.parent.node;
					var value = edge.field == null ? children(parent) : field(parent,edge.field);
					if (edge.index >= 0) value = at(value,edge.index);
					if (value != edge.node) return false;
					edge.checked = true;
					edge = edge.parent;
				}
			}
		} catch (_:Dynamic) { return false; }
		return true;
	}

	inline function push(node:Dynamic, parent:BarEdge, field:String, index:Int):Void {
		if (node != null && !seen.exists(node))
			pending.push(new BarEdge(node,parent,field,index));
	}

	// Reverse stack insertion preserves the recursive walk's first-visit order.
	public function step(field:(Dynamic,String)->Dynamic, children:Dynamic->Dynamic,
			length:Dynamic->Int, at:(Dynamic,Int)->Dynamic, limit:Int, deadline:Float):Void {
		var stop = nodes + limit;
		while (pending.length > 0 && nodes <= 1800) {
			if (nodes >= stop || haxe.Timer.stamp() >= deadline) return;
			var edge = pending.pop();
			var node = edge.node;
			if (seen.exists(node)) continue;
			seen.set(node,true);
			nodes++;
			var plan = BarHudPlan.of(node);
			if (plan.generic) generic++;
			if (plan.candidate) {
				candidates.push(node);
				paths.push(edge);
			}
			if (edge.depth == 18) continue;
			if (plan.inspectChildren) {
				var kids = children(node);
				var n = length(kids);
				// An unexpected huge list should use the streaming synchronous walk.
				if (n > 1801) throw "HUD child list exceeds recovery budget";
				while (n > 0) { n--; push(at(kids,n),edge,null,n); }
			}
			var i = plan.collections.length;
			while (i > 0) {
				var key = plan.collections[--i];
				var list = field(node,key);
				var n = length(list);
				if (n <= 64) while (n > 0) { n--; push(at(list,n),edge,key,n); }
			}
			i = plan.follow.length;
			while (i > 0) {
				var key = plan.follow[--i];
				push(field(node,key),edge,key,-1);
			}
		}
		complete = true;
	}
}
