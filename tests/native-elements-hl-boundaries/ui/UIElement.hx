package ui;
/** Actual HashLink object-array tree; only the native API boundary is substituted. */
class UIElement {
 public var visible:Bool=true;
 public var alpha:Float=1;
 public var parent:UIElement;
 public var children:Array<UIElement>=[];
 public function new(parent:UIElement=null) {
  this.parent=parent; if(parent!=null) parent.children.push(this);
 }
}
