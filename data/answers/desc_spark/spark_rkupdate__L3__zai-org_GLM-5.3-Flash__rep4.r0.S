# spark_rkupdate -- x86-64 GNU assembler, AT&T syntax, System V ABI
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Integer args:  rdi = n, rsi = s0, rdx = s, rcx = flux
# Double args:   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#                xmm5 = smalldens, xmm6 = smalle
#
# Per cell i (state values are 6 doubles/cell, flux 5 doubles/face):
#   alpha = c1 * s0[6i].rho        (c1 * rho0)
#   beta  = c2 * s[6i].rho         (c2 * rhoS)
#   lam   = c3 * dt / dx
#   A_k   = alpha*cand0_k + beta*candS_k - lam*(flux[5(i+1)+k] - flux[5i+k])
#           for k = 0..4, cand = (1, vx, vy, vz, E)
#   rho'  = max(A_0, smalldens)
#   v'_j  = A_{1+j} / rho'
#   E'    = max(A_4 / rho', smalle)
#   e'    = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
#   store (rho', v'_x, v'_y, v'_z, E', e') in s[6i..6i+5]

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    push   %rbp
    mov    %rsp, %rbp
    sub    $64, %rsp                 # scratch for A0..A4 (keeps 16-byte alignment)

    # lam = c3 * dt / dx
    movapd %xmm4, %xmm7
    mulsd  %xmm0, %xmm7              # c3 * dt
    divsd  %xmm1, %xmm7              # / dx
    movapd %xmm7, %xmm15             # xmm15 = lam (persistent)

    # persistent constants
    movapd %xmm5, %xmm8              # xmm8  = smalldens
    movapd %xmm6, %xmm9              # xmm9  = smalle
    movapd %xmm2, %xmm10             # xmm10 = c1
    movapd %xmm3, %xmm11             # xmm11 = c2

    # setup pointers
    mov    %rsi, %r8                 # r8  = s0 ptr (advanced per cell)
    mov    %rdx, %r9                 # r9  = s read ptr
    mov    %rdx, %r11                # r11 = s write ptr
    mov    %rcx, %r10                # r10 = flux ptr (left face of current cell)

    test   %rdi, %rdi
    jle    .Ldone

.Lloop:
    # ---- alpha = c1*rho0, beta = c2*rhoS ----
    movsd  (%r8), %xmm0              # rho0
    movsd  (%r9), %xmm1              # rhoS
    add    $48, %r8
    add    $48, %r9
    mulsd  %xmm10, %xmm0             # alpha (persistent in xmm0)
    mulsd  %xmm11, %xmm1             # beta  (persistent in xmm1)

    # ---- component 0: mass ----
    movsd  40(%r10), %xmm14
    subsd  (%r10), %xmm14            # fR0 - fL0
    mulsd  %xmm15, %xmm14            # lam * dflux
    movapd %xmm0, %xmm2
    addsd  %xmm1, %xmm2              # alpha + beta
    subsd  %xmm14, %xmm2             # A0
    movsd  %xmm2, (%rsp)
    add    $8, %r10

    # ---- component 1: x-momentum ----
    movsd  40(%r10), %xmm14
    subsd  (%r10), %xmm14
    mulsd  %xmm15, %xmm14
    movsd  -40(%r8), %xmm2           # vx0
    mulsd  %xmm0, %xmm2              # alpha*vx0
    movsd  -40(%r9), %xmm3           # vxS
    mulsd  %xmm1, %xmm3              # beta*vxS
    addsd  %xmm3, %xmm2
    subsd  %xmm14, %xmm2             # A1
    movsd  %xmm2, 8(%rsp)
    add    $8, %r10

    # ---- component 2: y-momentum ----
    movsd  40(%r10), %xmm14
    subsd  (%r10), %xmm14
    mulsd  %xmm15, %xmm14
    movsd  -32(%r8), %xmm2           # vy0
    mulsd  %xmm0, %xmm2
    movsd  -32(%r9), %xmm3           # vyS
    mulsd  %xmm1, %xmm3
    addsd  %xmm3, %xmm2
    subsd  %xmm14, %xmm2             # A2
    movsd  %xmm2, 16(%rsp)
    add    $8, %r10

    # ---- component 3: z-momentum ----
    movsd  40(%r10), %xmm14
    subsd  (%r10), %xmm14
    mulsd  %xmm15, %xmm14
    movsd  -24(%r8), %xmm2           # vz0
    mulsd  %xmm0, %xmm2
    movsd  -24(%r9), %xmm3           # vzS
    mulsd  %xmm1, %xmm3
    addsd  %xmm3, %xmm2
    subsd  %xmm14, %xmm2             # A3
    movsd  %xmm2, 24(%rsp)
    add    $8, %r10

    # ---- component 4: energy ----
    movsd  40(%r10), %xmm14
    subsd  (%r10), %xmm14
    mulsd  %xmm15, %xmm14
    movsd  -16(%r8), %xmm2           # E0 = rho0 * (E/rho)_0
    mulsd  %xmm0, %xmm2
    movsd  -16(%r9), %xmm3           # ES
    mulsd  %xmm1, %xmm3
    addsd  %xmm3, %xmm2
    subsd  %xmm14, %xmm2             # A4
    movsd  %xmm2, 32(%rsp)
    add    $8, %r10

    # ---- new density: max(A0, smalldens) ----
    movsd  (%rsp), %xmm0
    maxsd  %xmm8, %xmm0              # rho'
    movsd  %xmm0, (%r11)

    # ---- new velocities: A_j / rho' ----
    movsd  8(%rsp), %xmm1
    divsd  %xmm0, %xmm1              # vx'
    movsd  %xmm1, 8(%r11)

    movsd  16(%rsp), %xmm2
    divsd  %xmm0, %xmm2              # vy'
    movsd  %xmm2, 16(%r11)

    movsd  24(%rsp), %xmm3
    divsd  %xmm0, %xmm3              # vz'
    movsd  %xmm3, 24(%r11)

    # ---- |v'|^2 ----
    movapd %xmm1, %xmm4
    mulsd  %xmm1, %xmm4              # vx'^2
    movapd %xmm2, %xmm5
    mulsd  %xmm2, %xmm5              # vy'^2
    addsd  %xmm5, %xmm4
    movapd %xmm3, %xmm5
    mulsd  %xmm3, %xmm5              # vz'^2
    addsd  %xmm5, %xmm4              # |v'|^2

    # ---- new total specific energy: max(A4/rho', smalle) ----
    movsd  32(%rsp), %xmm5
    divsd  %xmm0, %xmm5
    maxsd  %xmm9, %xmm5              # E'
    movsd  %xmm5, 32(%r11)

    # ---- new internal specific energy: max(E' - 0.5*|v'|^2, smalle) ----
    movsd  .Lchalf(%rip), %xmm6
    mulsd  %xmm6, %xmm4              # 0.5 * |v'|^2
    subsd  %xmm4, %xmm5              # E' - 0.5*|v'|^2
    maxsd  %xmm9, %xmm5              # e'
    movsd  %xmm5, 40(%r11)

    add    $48, %r11
    dec    %rdi
    jnz    .Lloop

.Ldone:
    leave
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lchalf:
    .double 0.5
