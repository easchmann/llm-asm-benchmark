! Timing variants of the Spark oracle wrappers (fp_spark_*): the Flash-X arrays stay allocated
! between calls and the read-only inputs are copied into them only when fresh /= 0 (the caller
! passes a new pencil); in/out state (rkupdate's s) is copied on every call.  The outputs and
! the Flash-X calls are those of spark_oracle.
#include "Simulation.h"
#include "constants.h"
#include "Spark.h"
module spark_perf
  use, intrinsic :: iso_c_binding
  use Hydro_data
  use hy_rk_interface, only: hy_rk_getFaceFlux, hy_rk_getFlatteningLimiter, &
                             hy_rk_shockDetect, hy_rk_updateSoln
  use Grid_tile, only: Grid_tile_t
  use spark_oracle, only: load_unk, set_limits, STG, hy_rk_getFaceFlux_riemann, Hydro_computeDt
  implicit none
  real, allocatable, save :: st(:,:,:,:), tmp(:,:,:,:), f3(:,:,:)
  real, allocatable, save :: rope(:,:,:,:), up(:,:,:,:), um(:,:,:,:)
  real, allocatable, save :: fx(:,:,:,:), fy(:,:,:,:), fz(:,:,:,:), sflux(:,:,:,:)
  real, allocatable, save :: grav(:,:,:,:), ones(:,:,:), xc(:)
  real, allocatable, save, target :: ust(:,:,:,:)
contains

  ! (re)allocate the arrays of a pencil over cells lo..hi
  subroutine alloc(lo, hi, nv)
    integer, intent(in) :: lo, hi, nv
    if (allocated(st)) deallocate(st, f3, rope, up, um, fx, fy, fz, sflux)
    allocate(st(NUNK_VARS, lo:hi, 1, 1), f3(lo:hi, 1, 1))
    allocate(rope(nv, lo:hi, 1, 1), up(nv, lo:hi, 1, 1), um(nv, lo:hi, 1, 1))
    allocate(fx(5, lo:hi, 1, 1), fy(5, lo:hi, 1, 1), fz(5, lo:hi, 1, 1), sflux(5, lo:hi, 1, 1))
  end subroutine

  subroutine fp_spark_flattening(n, q, flat, fresh) bind(C)
    integer(c_long), value :: n, fresh
    real(c_double), intent(in) :: q(7, -3:n+2)
    real(c_double), intent(out) :: flat(0:n-1)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    if (fresh /= 0) then
      call alloc(-3, int(n) + 2, 7)
      call load_unk(st, -3, int(n) + 2, q, -3)
    end if
    call set_limits(limits, 1, int(n) - 2)
    hy_flattening = .true.
    call hy_rk_getFlatteningLimiter(STG, st, f3, limits, [-3, 1, 1])
    flat = f3(0:n-1, 1, 1)
  end subroutine

  subroutine fp_spark_weno(n, q, eint, flat, smalldens, smallpres, qm, qp, fresh) bind(C)
    integer(c_long), value :: n, fresh
    real(c_double), intent(in) :: q(7, -2:n+1), eint(-2:n+1), flat(0:n-1)
    real(c_double), value :: smalldens, smallpres
    real(c_double), intent(out) :: qm(7, 0:n-1), qp(7, 0:n-1)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    if (fresh /= 0) then
      call alloc(-3, int(n) + 2, 7)
      call load_unk(st, -3, int(n) + 2, q, -2)
      st(EINT_VAR, -2:n+1, 1, 1) = eint
      f3 = 1.
      f3(0:n-1, 1, 1) = flat
    end if
    call set_limits(limits, 1, int(n) - 2)
    hy_smalldens = smalldens; hy_smallpres = smallpres
    hy_tiny = 1.e-300; hy_hybridRiemann = .false.; hy_cvisc = 0.
    call hy_rk_getFaceFlux(STG, st, f3, fx, fy, fz, limits, [1., 1., 1.], &
                           rope, sflux, up, um, [-3, 1, 1])
    qm = um(:, 0:n-1, 1, 1)
    qp = up(:, 0:n-1, 1, 1)
  end subroutine

  subroutine fp_spark_riemann(n, qm, qp, shock, hybrid, tiny, flux, fresh) bind(C)
    integer(c_long), value :: n, hybrid, fresh
    real(c_double), intent(in) :: qm(7, -1:n), qp(7, -1:n)
    integer(c_long), intent(in) :: shock(-1:n)
    real(c_double), value :: tiny
    real(c_double), intent(out) :: flux(5, 0:n)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    if (fresh /= 0) then
      call alloc(-4, int(n) + 3, 7)
      st = 1.
      st(SHOK_VAR, :, 1, 1) = 0.
      st(SHOK_VAR, -1:n, 1, 1) = real(shock)
      f3 = 1.
      up = 1.; um = 1.
      up(:, -1:n, 1, 1) = qp
      um(:, -1:n, 1, 1) = qm
    end if
    call set_limits(limits, 0, int(n) - 1)
    hy_tiny = tiny; hy_hybridRiemann = hybrid /= 0
    call hy_rk_getFaceFlux_riemann(STG, st, f3, fx, fy, fz, limits, [1., 1., 1.], &
                                   rope, sflux, up, um, [-4, 1, 1])
    flux = fx(:, 0:n, 1, 1)
  end subroutine

  subroutine fp_spark_faceflux(n, q, eint, shock, hybrid, tiny, smalldens, smallpres, cvisc, &
                               flux, fresh) bind(C)
    integer(c_long), value :: n, hybrid, fresh
    real(c_double), intent(in) :: q(7, -4:n+3), eint(-4:n+3)
    integer(c_long), intent(in) :: shock(-1:n)
    real(c_double), value :: tiny, smalldens, smallpres, cvisc
    real(c_double), intent(out) :: flux(5, 0:n)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    if (fresh /= 0) then
      call alloc(-4, int(n) + 3, 7)
      call load_unk(st, -4, int(n) + 3, q, -4)
      st(EINT_VAR, :, 1, 1) = eint
      st(SHOK_VAR, -1:n, 1, 1) = real(shock)
    end if
    call set_limits(limits, 0, int(n) - 1)
    hy_flattening = .true.
    hy_tiny = tiny; hy_hybridRiemann = hybrid /= 0; hy_cvisc = cvisc
    hy_smalldens = smalldens; hy_smallpres = smallpres
    call hy_rk_getFlatteningLimiter(STG, st, f3, limits, [-4, 1, 1])
    call hy_rk_getFaceFlux(STG, st, f3, fx, fy, fz, limits, [1., 1., 1.], &
                           rope, sflux, up, um, [-4, 1, 1])
    flux = fx(:, 0:n, 1, 1)
  end subroutine

  subroutine fp_spark_shockdetect(n, q, tiny, shock, fresh) bind(C)
    integer(c_long), value :: n, fresh
    real(c_double), intent(in) :: q(7, -1:n)
    real(c_double), value :: tiny
    integer(c_long), intent(out) :: shock(0:n-1)
    integer :: lim(LOW:HIGH, MDIM)
    if (fresh /= 0) then
      call alloc(-1, int(n), 1)
      call load_unk(st, -1, int(n), q, -1)
    end if
    lim = 1
    lim(LOW, IAXIS) = -1; lim(HIGH, IAXIS) = int(n)
    hy_tiny = tiny
    call hy_rk_shockDetect(st, f3, lim, [-1, 1, 1])
    shock = nint(st(SHOK_VAR, 0:n-1, 1, 1), c_long)
  end subroutine

  function fp_spark_cfldt(n, q, dx, cfl, fresh) result(dt) bind(C)
    integer(c_long), value :: n, fresh
    real(c_double), intent(in) :: q(7, 0:n-1)
    real(c_double), value :: dx, cfl
    real(c_double) :: dt
    real, pointer :: U(:,:,:,:)
    real :: one(1), zero(1)
    integer :: lim(LOW:HIGH, MDIM), loc(5)
    type(Grid_tile_t) :: tile
    if (fresh /= 0) then
      if (allocated(ust)) deallocate(ust, xc, f3)
      allocate(ust(NUNK_VARS, 0:n-1, 1, 1), xc(0:n-1), f3(0:n-1, 1, 1))
      call load_unk(ust, 0, int(n) - 1, q, 0)
    end if
    U => ust
    lim = 1
    lim(LOW, IAXIS) = 0; lim(HIGH, IAXIS) = int(n) - 1
    xc = 0.; f3(:, 1, 1) = dx; one = 1.; zero = 0.
    hy_cfl = cfl; hy_useHydro = .true.; hy_updateHydroFluxes = .true.
    hy_hydroComputeDtFirstCall = .false.; hy_geometry = CARTESIAN; hy_meshMe = 0; hy_lChyp = 0.
    dt = huge(1.0); loc = 0
    call Hydro_computeDt(tile, xc, f3(:, 1, 1), xc, zero, one, zero, zero, one, zero, &
                         lim, lim, U, dt, loc)
  end function

  subroutine fp_spark_rkupdate(n, s0, s, flux, dt, dx, c1, c2, c3, smalldens, smalle, fresh) bind(C)
    integer(c_long), value :: n, fresh
    real(c_double), intent(in) :: s0(6, 0:n-1), flux(5, 0:n)
    real(c_double), intent(inout) :: s(6, 0:n-1)
    real(c_double), value :: dt, dx, c1, c2, c3, smalldens, smalle
    real :: yl(1)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    if (fresh /= 0) then
      if (allocated(tmp)) deallocate(st, tmp, fx, grav, ones, xc)
      allocate(st(NUNK_VARS, 0:n-1, 1, 1), tmp(NUNK_VARS, 0:n-1, 1, 1), fx(NFLUXES, 0:n, 1, 1))
      allocate(grav(MDIM, 0:n-1, 1, 1), ones(0:n-1, 1, 1), xc(0:n-1))
      tmp = 0.
      call put6(tmp, s0)
      fx = 0.; fx(1:5, :, 1, 1) = flux
      grav = 0.; ones = 1.; xc = 0.
    end if
    st = 0.
    call put6(st, s)
    yl = 0.
    call set_limits(limits, 0, int(n) - 1)
    hy_coeffArray = 0.
    hy_coeffArray(STG, 1) = c1; hy_coeffArray(STG, 2) = c2; hy_coeffArray(STG, 3) = c3
    hy_smalldens = smalldens; hy_smallE = smalle; hy_geometry = CARTESIAN
    call hy_rk_updateSoln(STG, st, tmp, grav, fx, fx, fx, [dx, 1._c_double, 1._c_double], &
                          ones, ones, ones, ones, xc, xc, xc, yl, yl, dt, dt, limits, &
                          [0, 1, 1], [0, 1, 1])
    s(1, :) = st(DENS_VAR, :, 1, 1)
    s(2, :) = st(VELX_VAR, :, 1, 1)
    s(3, :) = st(VELY_VAR, :, 1, 1)
    s(4, :) = st(VELZ_VAR, :, 1, 1)
    s(5, :) = st(ENER_VAR, :, 1, 1)
    s(6, :) = st(EINT_VAR, :, 1, 1)
  contains
    subroutine put6(a, b)
      real, intent(inout) :: a(NUNK_VARS, 0:n-1, 1, 1)
      real(c_double), intent(in) :: b(6, 0:n-1)
      a(DENS_VAR, :, 1, 1) = b(1, :)
      a(VELX_VAR, :, 1, 1) = b(2, :)
      a(VELY_VAR, :, 1, 1) = b(3, :)
      a(VELZ_VAR, :, 1, 1) = b(4, :)
      a(ENER_VAR, :, 1, 1) = b(5, :)
      a(EINT_VAR, :, 1, 1) = b(6, :)
    end subroutine
  end subroutine
end module
