! C-callable oracle wrappers around the expanded Spark routines (1D setup).
! Every wrapper takes the C pencil arrays of the matching port; the kernels that build
! RHOE themselves (weno, faceflux) also take EINT, with the caller's RHOE = DENS*EINT.
#include "Simulation.h"
#include "constants.h"
#include "Spark.h"
module spark_oracle
  use, intrinsic :: iso_c_binding
  use Hydro_data
  use hy_rk_interface, only: hy_rk_getFaceFlux, hy_rk_getFlatteningLimiter, &
                             hy_rk_shockDetect, hy_rk_updateSoln
  use Grid_tile, only: Grid_tile_t
  implicit none
  interface
    subroutine hy_rk_getFaceFlux_riemann(stage, starState, flat3d, flx, fly, flz, limits, &
                                         deltas, scr_rope, scr_flux, scr_uPlus, scr_uMinus, loGC)
      integer, intent(IN) :: stage, loGC(3)
      real, dimension(1:, loGC(1):, loGC(2):, loGC(3):), intent(IN) :: starState
      real, dimension(1:, loGC(1):, loGC(2):, loGC(3):), intent(OUT) :: flx, fly, flz
      real, dimension(1:, loGC(1):, loGC(2):, loGC(3):), intent(INOUT) :: &
        scr_rope, scr_flux, scr_uPlus, scr_uMinus
      real, dimension(loGC(1):, loGC(2):, loGC(3):), intent(IN) :: flat3d
      integer, dimension(LOW:HIGH, MDIM, MAXSTAGE), intent(IN) :: limits
      real, dimension(MDIM), intent(IN) :: deltas
    end subroutine
    subroutine Hydro_computeDt(blockDesc, x, dx, uxgrid, y, dy, uygrid, z, dz, uzgrid, &
                               blkLimits, blkLimitsGC, U, dtCheck, dtMinLoc, extraInfo)
      import :: Grid_tile_t
      type(Grid_tile_t), intent(IN) :: blockDesc
      integer, dimension(LOW:HIGH,MDIM), intent(IN) :: blkLimits, blkLimitsGC
      real, dimension(blkLimitsGC(LOW,IAXIS):blkLimitsGC(HIGH,IAXIS)), intent(IN) :: x, dx, uxgrid
      real, dimension(blkLimitsGC(LOW,JAXIS):blkLimitsGC(HIGH,JAXIS)), intent(IN) :: y, dy, uygrid
      real, dimension(blkLimitsGC(LOW,KAXIS):blkLimitsGC(HIGH,KAXIS)), intent(IN) :: z, dz, uzgrid
      real, pointer :: U(:,:,:,:)
      real, intent(INOUT) :: dtCheck
      integer, intent(INOUT) :: dtMinLoc(5)
      real, optional, intent(INOUT) :: extraInfo
    end subroutine
  end interface
  integer, parameter :: STG = 1
contains

  ! Unknown array over cells lo..hi from 7-primitive C cells (RHOE is not stored there).
  subroutine load_unk(st, lo, hi, q, qlo)
    integer, intent(in) :: lo, hi, qlo
    real, intent(out) :: st(NUNK_VARS, lo:hi, 1, 1)
    real(c_double), intent(in) :: q(:, qlo:)
    integer :: i, c
    st = 0.
    do i = lo, hi
      c = min(max(i, qlo), qlo + size(q, 2) - 1)   ! pad beyond the C array by copying edges
      st(DENS_VAR, i, 1, 1) = q(1, c)
      st(VELX_VAR, i, 1, 1) = q(2, c)
      st(VELY_VAR, i, 1, 1) = q(3, c)
      st(VELZ_VAR, i, 1, 1) = q(4, c)
      st(PRES_VAR, i, 1, 1) = q(5, c)
      st(GAMC_VAR, i, 1, 1) = q(6, c)
      st(EINT_VAR, i, 1, 1) = q(7, c) / q(1, c)
    end do
  end subroutine

  subroutine set_limits(limits, lo, hi)
    integer, intent(out) :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    integer, intent(in) :: lo, hi
    limits = 1
    limits(LOW, IAXIS, STG) = lo
    limits(HIGH, IAXIS, STG) = hi
  end subroutine

  subroutine fo_spark_flattening(n, q, flat) bind(C)
    integer(c_long), value :: n
    real(c_double), intent(in) :: q(7, -3:n+2)
    real(c_double), intent(out) :: flat(0:n-1)
    real :: st(NUNK_VARS, -3:n+2, 1, 1), f3(-3:n+2, 1, 1)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    call load_unk(st, -3, int(n) + 2, q, -3)
    call set_limits(limits, 1, int(n) - 2)
    hy_flattening = .true.
    call hy_rk_getFlatteningLimiter(STG, st, f3, limits, [-3, 1, 1])
    flat = f3(0:n-1, 1, 1)
  end subroutine

  subroutine fo_spark_weno(n, q, eint, flat, smalldens, smallpres, qm, qp) bind(C)
    integer(c_long), value :: n
    real(c_double), intent(in) :: q(7, -2:n+1), eint(-2:n+1), flat(0:n-1)
    real(c_double), value :: smalldens, smallpres
    real(c_double), intent(out) :: qm(7, 0:n-1), qp(7, 0:n-1)
    real :: st(NUNK_VARS, -3:n+2, 1, 1), f3(-3:n+2, 1, 1)
    real, dimension(7, -3:n+2, 1, 1) :: rope, up, um
    real, dimension(5, -3:n+2, 1, 1) :: fx, fy, fz, sflux
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    call load_unk(st, -3, int(n) + 2, q, -2)
    st(EINT_VAR, -2:n+1, 1, 1) = eint
    f3 = 1.
    f3(0:n-1, 1, 1) = flat
    call set_limits(limits, 1, int(n) - 2)
    hy_smalldens = smalldens; hy_smallpres = smallpres
    hy_tiny = 1.e-300; hy_hybridRiemann = .false.; hy_cvisc = 0.
    call hy_rk_getFaceFlux(STG, st, f3, fx, fy, fz, limits, [1., 1., 1.], &
                           rope, sflux, up, um, [-3, 1, 1])
    qm = um(:, 0:n-1, 1, 1)
    qp = up(:, 0:n-1, 1, 1)
  end subroutine

  subroutine fo_spark_riemann(n, qm, qp, shock, hybrid, tiny, flux) bind(C)
    integer(c_long), value :: n, hybrid
    real(c_double), intent(in) :: qm(7, -1:n), qp(7, -1:n)
    integer(c_long), intent(in) :: shock(-1:n)
    real(c_double), value :: tiny
    real(c_double), intent(out) :: flux(5, 0:n)
    real :: st(NUNK_VARS, -4:n+3, 1, 1), f3(-4:n+3, 1, 1)
    real, dimension(7, -4:n+3, 1, 1) :: rope, up, um
    real, dimension(5, -4:n+3, 1, 1) :: fx, fy, fz, sflux
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    st = 1.
    st(SHOK_VAR, :, 1, 1) = 0.
    st(SHOK_VAR, -1:n, 1, 1) = real(shock)
    f3 = 1.
    up = 1.; um = 1.
    up(:, -1:n, 1, 1) = qp
    um(:, -1:n, 1, 1) = qm
    call set_limits(limits, 0, int(n) - 1)
    hy_tiny = tiny; hy_hybridRiemann = hybrid /= 0
    call hy_rk_getFaceFlux_riemann(STG, st, f3, fx, fy, fz, limits, [1., 1., 1.], &
                                   rope, sflux, up, um, [-4, 1, 1])
    flux = fx(:, 0:n, 1, 1)
  end subroutine

  subroutine fo_spark_faceflux(n, q, eint, shock, hybrid, tiny, smalldens, smallpres, cvisc, &
                               flux) bind(C)
    integer(c_long), value :: n, hybrid
    real(c_double), intent(in) :: q(7, -4:n+3), eint(-4:n+3)
    integer(c_long), intent(in) :: shock(-1:n)
    real(c_double), value :: tiny, smalldens, smallpres, cvisc
    real(c_double), intent(out) :: flux(5, 0:n)
    real :: st(NUNK_VARS, -4:n+3, 1, 1), f3(-4:n+3, 1, 1)
    real, dimension(7, -4:n+3, 1, 1) :: rope, up, um
    real, dimension(5, -4:n+3, 1, 1) :: fx, fy, fz, sflux
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    call load_unk(st, -4, int(n) + 3, q, -4)
    st(EINT_VAR, :, 1, 1) = eint
    st(SHOK_VAR, -1:n, 1, 1) = real(shock)
    call set_limits(limits, 0, int(n) - 1)
    hy_flattening = .true.
    hy_tiny = tiny; hy_hybridRiemann = hybrid /= 0; hy_cvisc = cvisc
    hy_smalldens = smalldens; hy_smallpres = smallpres
    call hy_rk_getFlatteningLimiter(STG, st, f3, limits, [-4, 1, 1])
    call hy_rk_getFaceFlux(STG, st, f3, fx, fy, fz, limits, [1., 1., 1.], &
                           rope, sflux, up, um, [-4, 1, 1])
    flux = fx(:, 0:n, 1, 1)
  end subroutine

  subroutine fo_spark_shockdetect(n, q, tiny, shock) bind(C)
    integer(c_long), value :: n
    real(c_double), intent(in) :: q(7, -1:n)
    real(c_double), value :: tiny
    integer(c_long), intent(out) :: shock(0:n-1)
    real :: st(NUNK_VARS, -1:n, 1, 1), vc(-1:n, 1, 1)
    integer :: lim(LOW:HIGH, MDIM)
    call load_unk(st, -1, int(n), q, -1)
    lim = 1
    lim(LOW, IAXIS) = -1; lim(HIGH, IAXIS) = int(n)
    hy_tiny = tiny
    call hy_rk_shockDetect(st, vc, lim, [-1, 1, 1])
    shock = nint(st(SHOK_VAR, 0:n-1, 1, 1), c_long)
  end subroutine

  function fo_spark_cfldt(n, q, dx, cfl) result(dt) bind(C)
    integer(c_long), value :: n
    real(c_double), intent(in) :: q(7, 0:n-1)
    real(c_double), value :: dx, cfl
    real(c_double) :: dt
    real, target :: st(NUNK_VARS, 0:n-1, 1, 1)
    real, pointer :: U(:,:,:,:)
    real :: xs(0:n-1), dxs(0:n-1), ux(0:n-1), one(1), zero(1)
    integer :: lim(LOW:HIGH, MDIM), loc(5)
    type(Grid_tile_t) :: tile
    call load_unk(st, 0, int(n) - 1, q, 0)
    U => st
    lim = 1
    lim(LOW, IAXIS) = 0; lim(HIGH, IAXIS) = int(n) - 1
    xs = 0.; dxs = dx; ux = 0.; one = 1.; zero = 0.
    hy_cfl = cfl; hy_useHydro = .true.; hy_updateHydroFluxes = .true.
    hy_hydroComputeDtFirstCall = .false.; hy_geometry = CARTESIAN; hy_meshMe = 0; hy_lChyp = 0.
    dt = huge(1.0); loc = 0
    call Hydro_computeDt(tile, xs, dxs, ux, zero, one, zero, zero, one, zero, &
                         lim, lim, U, dt, loc)
  end function

  subroutine fo_spark_rkupdate(n, s0, s, flux, dt, dx, c1, c2, c3, smalldens, smalle) bind(C)
    integer(c_long), value :: n
    real(c_double), intent(in) :: s0(6, 0:n-1), flux(5, 0:n)
    real(c_double), intent(inout) :: s(6, 0:n-1)
    real(c_double), value :: dt, dx, c1, c2, c3, smalldens, smalle
    real :: st(NUNK_VARS, 0:n-1, 1, 1), tmp(NUNK_VARS, 0:n-1, 1, 1)
    real :: fx(NFLUXES, 0:n, 1, 1), grav(MDIM, 0:n-1, 1, 1), ones(0:n-1, 1, 1)
    real :: xc(0:n-1), yl(1)
    integer :: limits(LOW:HIGH, MDIM, MAXSTAGE)
    st = 0.; tmp = 0.
    call put6(tmp, s0); call put6(st, s)
    fx = 0.; fx(1:5, :, 1, 1) = flux
    grav = 0.; ones = 1.; xc = 0.; yl = 0.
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
