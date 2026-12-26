# spark_rkupdate -- RK stage update for a 1D sweep of cells.
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c),
#   xmm5 = smalldens, xmm6 = smalle
#
# State per cell (6 doubles): rho, vx, vy, vz, q (total E/mass), e (internal).
# Flux per face (5 doubles): mass, mx, my, mz, E.

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

spark_rkupdate:
    # ---- hoisted scalars / broadcasts -------------------------------------
    vmovsd      xmm9,  .Lhalf(%rip)     # xmm9  = 0.5
    vbroadcastsd ymm2, xmm2              # ymm2  = a  (c1)
    vbroadcastsd ymm3, xmm3              # ymm3  = b  (c2)
    vbroadcastsd ymm7, xmm1              # ymm7  = dx (all lanes)
    vmulsd      xmm8,  xmm0, xmm4       # theta = c3 * dt
    vbroadcastsd ymm8,  xmm8              # ymm8  = theta (all lanes)
                                         # xmm5 = smalldens, xmm6 = smalle

.Lloop:
    # ---- load densities ----------------------------------------------------
    vmovsd      xmm0,  (%rsi)           # rho0  (from s0)
    vmovsd      xmm1,  (%rdx)           # rho_s (from s)
    vbroadcastsd ymm0,  xmm0
    vbroadcastsd ymm1,  xmm1

    # ---- conservative vectors rho*(vx,vy,vz,q) ------------------------------
    vmovupd     ymm10, 8(%rsi)          # (vx0, vy0, vz0, q0)
    vmulpd      ymm10, ymm10, ymm0      # U0^4  = (mx0, my0, mz0, E0)
    vmovupd     ymm11, 8(%rdx)          # (vx_s, vy_s, vz_s, q_s)
    vmulpd      ymm11, ymm11, ymm1      # Us^4  = (mx_s, my_s, mz_s, E_s)

    # ---- theta * (F+ - F-)/dx for (mx,my,mz,E) -------------------------------
    vmovupd     ymm12, 40(%rcx)         # F+ (face i+1)
    vsubpd      ymm12, ymm12, 8(%rcx)   # minus F- (face i)
    vdivpd      ymm12, ymm12, ymm7      # / dx
    vmulpd      ymm12, ymm12, ymm8      # * theta

    # ---- theta * (F+ - F-)/dx for mass ---------------------------------------
    vmovsd      xmm4,  40(%rcx)         # F+_mass
    vsubsd      xmm4,  xmm4, (%rcx)     # - F-_mass
    vdivsd      xmm4,  xmm4, xmm7       # / dx
    vmulsd      xmm4,  xmm4, xmm8       # * theta

    # ---- rho~ = a*rho0 + b*rho_s - theta*DF_rho -------------------------------
    vmulsd      xmm15, xmm2,  xmm0      # a * rho0
    vmulsd      xmm13, xmm3,  xmm1      # b * rho_s
    vaddsd      xmm15, xmm15, xmm13
    vsubsd      xmm15, xmm15, xmm4      # rho~
    vmaxsd      xmm15, xmm15, xmm5      # rho+ = max(rho~, smalldens)
    vbroadcastsd ymm15, xmm15

    # ---- U = a*U0 + b*Us - theta*DF ; divide by rho+ --------------------------
    vmulpd      ymm14, ymm2,  ymm10     # a * U0
    vaddpd      ymm14, ymm14, ymm11     # + b * Us
    vsubpd      ymm14, ymm14, ymm12     # - theta*DF  -> (mx~, my~, mz~, E~)
    vdivpd      ymm14, ymm14, ymm15     # / rho+ -> (vx+, vy+, vz+, q~raw)
    vextractf128 xmm13, ymm14, $1        # xmm13 = (vz+, q~raw)

    # ---- q+ = max(smalle, q~) -------------------------------------------------
    vunpckhpd   xmm0,  xmm13, xmm13     # q~ raw in low lane
    vmaxsd      xmm0,  xmm0,  xmm6      # q+ = max(smalle, E~/rho+)

    # ---- e+ = max(smalle, q+ - 0.5*|u+|^2) ------------------------------------
    vmulpd      xmm11, xmm14, xmm14     # (vx+^2, vy+^2)
    vhaddpd     xmm11, xmm11, xmm11     # vx+^2 + vy+^2
    vmulsd      xmm10, xmm13, xmm13     # vz+^2
    vaddsd      xmm10, xmm11, xmm10     # vx^2 + vy^2 + vz^2
    vmulsd      xmm10, xmm10, xmm9      # k+ = 0.5 * |u+|^2
    vsubsd      xmm10, xmm0,  xmm10     # q+ - k+
    vmaxsd      xmm10, xmm10, xmm6      # e+ = max(smalle, ...)

    # ---- store (rho+, vx+, vy+, vz+, q+, e+) ----------------------------------
    vmovsd      (%rdx),  xmm15          # rho+
    vmovups     8(%rdx), xmm14          # vx+, vy+
    vpunpcklqdq xmm13, xmm13, xmm0      # (vz+, q+)
    vmovups     24(%rdx), xmm13
    vmovsd      40(%rdx), xmm10         # e+

    add         rcx, $40                # next face pair
    add         rsi, $48                # next s0 cell
    add         rdx, $48                # next s cell
    dec         rdi
    jnz         .Lloop

    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
