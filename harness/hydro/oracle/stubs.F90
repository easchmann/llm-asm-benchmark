! Minimal stand-ins for the two Flash-X modules the Spark kernels use.
module Driver_interface
  implicit none
contains
  subroutine Driver_abort(msg)
    character(len=*), intent(in) :: msg
    write(0,*) 'Driver_abort: ', msg
    error stop 1
  end subroutine
end module

module Grid_tile
  implicit none
  type :: Grid_tile_t
    integer :: level = 1
  end type
end module
