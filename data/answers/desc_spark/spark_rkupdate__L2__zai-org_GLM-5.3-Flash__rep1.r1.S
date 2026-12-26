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
    # theta = c * dt (computed before xmm0/xmm4 are reused)
    vmulsd      %xmm4, %xmm0, %xmm8         # xmm8  = theta = dt * c3
    vbroadcastsd %xmm8, %ymm8               # ymm8  = theta (all lanes)
    vbroadcastsd %xmm2, %ymm2               # ymm2  = a  (c1)
    vbroadcastsd %xmm3, %ymm3               # ymm3  = b  (c2)
    vbroadcastsd %xmm1, %ymm7               # ymm7  = dx (all lanes)
    vmovsd      .Lhalf(%rip), %xmm9         # xmm9  = 0.5
                                            # xmm5 = smalldens, xmm6 = smalle

.Lloop:
    # ---- load densities -----------------------------------------------------
    vmovsd      (%rsi), %xmm0               # rho0  (from s0)
    vbroadcastsd %xmm0, %ymm0
    vmovsd      (%rdx), %xmm1               # rho_s (from s)
    vbroadcastsd %xmm1, %ymm1

    # ---- conservative vectors rho*(vx,vy,vz,q) -------------------------------
    vmovupd     8(%rsi), %ymm10             # (vx0, vy0, vz0, q0)
    vmulpd      %ymm0, %ymm10, %ymm10       # U0 = rho0*(vx0,vy0,vz0,q0)
    vmovupd     8(%rdx), %ymm11             # (vx_s, vy_s, vz0, q_s)
    vmulpd      %ymm1, %ymm11, %ymm11       # Us = rho_s*(...)
    vmulpd      %ymm3, %ymm11, %ymm11       # b * Us

    # ---- theta * (F+ - F-)/dx for (mx,my,mz,E) -------------------------------
    vmovupd     48(%rcx), %ymm12            # F+ comps 1..4 (face i+1)
    vsubpd      8(%rcx), %ymm12, %ymm12     # minus F- comps 1..4 (face i)
    vdivpd      %ymm7, %ymm12, %ymm12       # / dx
    vmulpd      %ymm8, %ymm12, %ymm12       # * theta

    # ---- theta * (F+ - F-)/dx for mass ---------------------------------------
    vmovsd      40(%rcx), %xmm4             # F+ mass (face i+1)
    vsubsd      (%rcx), %xmm4, %xmm4        # - F- mass (face i)
    vdivsd      %xmm7, %xmm4, %xmm4         # / dx (lane 0 of ymm7)
    vmulsd      %xmm8, %xmm4, %xmm4         # * theta

    # ---- rho~ = a*rho0 + b*rho_s - theta*DF_rho -------------------------------
    vmulsd      %xmm0, %xmm2, %xmm15        # a * rho0
    vmulsd      %xmm1, %xmm3, %xmm13        # b * rho_s
    vaddsd      %xmm13, %xmm15, %xmm15
    vsubsd      %xmm4, %xmm15, %xmm15       # rho~
    vmaxsd      %xmm5, %xmm15, %xmm15       # rho+ = max(rho~, smalldens)
    vbroadcastsd %xmm15, %ymm15

    # ---- U = a*U0 + b*Us - theta*DF ; divide by rho+ --------------------------
    vmulpd      %ymm10, %ymm2, %ymm14       # a * U0
    vaddpd      %ymm11, %ymm14, %ymm14      # + b * Us
    vsubpd      %ymm12, %ymm14, %ymm14      # - theta*DF  -> (mx~, my~, mz~, E~)
    vdivpd      %ymm15, %ymm14, %ymm14      # / rho+ -> (vx+, vy+, vz+, q~raw)
    vextractf128 $1, %ymm14, %xmm13         # xmm13 = (vz+, q~raw)

    # ---- q+ = max(smalle, q~) -------------------------------------------------
    vunpckhpd   %xmm13, %xmm13, %xmm0       # q~ raw in low lane
    vmaxsd      %xmm6, %xmm0, %xmm0         # q+ = max(smalle, E~/rho+)

    # ---- e+ = max(smalle, q+ - 0.5*|u+|^2) ------------------------------------
    vmulpd      %xmm14, %xmm14, %xmm11      # (vx+^2, vy+^2)
    vhaddpd     %xmm11, %xmm11, %xmm11      # vx+^2 + vy+^2
    vmulsd      %xmm13, %xmm13, %xmm10      # vz+^2
    vaddsd      %xmm11, %xmm10, %xmm10      # vx^2 + vy^2 + vz^2
    vmulsd      %xmm9, %xmm10, %xmm10       # k+ = 0.5 * |u+|^2
    vsubsd      %xmm10, %xmm0, %xmm10       # q+ - k+
    vmaxsd      %xmm6, %xmm10, %xmm10       # e+ = max(smalle, ...)

    # ---- store (rho+, vx+, vy+, vz+, q+, e+) ----------------------------------
    vmovsd      %xmm15, (%rdx)              # rho+
    vmovups     %xmm14, 8(%rdx)             # vx+, vy+
    vpunpcklqdq %xmm0, %xmm13, %xmm13       # (vz+, q+)
    vmovups     %xmm13, 24(%rdx)
    vmovsd      %xmm10, 40(%rdx)            # e+

    add         $40, %rcx                   # next face
    add         $48, %rsi                   # next s0 cell
    add         $48, %rdx                   # next s cell
    dec         %rdi
    jnz         .Lloop

    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5
