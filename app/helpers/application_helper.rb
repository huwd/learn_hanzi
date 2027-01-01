module ApplicationHelper
  def hanzi_size_class(text)
    case text.length
    when 1, 2 then "text-9xl"
    when 3    then "text-8xl"
    else           "text-7xl"
    end
  end

  # A navigation link that marks itself with aria-current="page" when the
  # request is for its path or a page beneath it, so the house style can
  # show where the user is without a separate "active" class.
  def nav_link_to(name, path)
    current = request.path == path || request.path.start_with?("#{path}/")
    link_to name, path, aria: { current: ("page" if current) }
  end
end
