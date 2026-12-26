# spark_rkupdate: Runge-Kutta style cell update (scalar SSE2, AT&T syntax)
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Register use:
#   rdi = loop counter, rsi = s0 cell pointer, rdx = s cell pointer,
#   r8  = flux left-face pointer (flux + 40*i)
#   xmm8 = coef = -(dt/dx), xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#   xmm10 = rho0, xmm11 = rho (current cell)
# Stack scratch: W[k] stored at 8*k(%rsp), k = 0..4

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret

    subq    $40, %rsp                       # scratch for W[0..4]

    # coef = -(dt/dx)
    movapd  %xmm0, %xmm8
    divsd   %xmm1, %xmm8
    xorpd   .LCsign(%rip), %xmm8

    movq    %rcx, %r8                       # flux cursor

.Lloop:
    movsd   (%rsi), %xmm10                  # rho0
    movsd   (%rdx), %xmm11                  # rho

    # ---- W[0] = c1*rho0 + c2*rho + c3*(coef*(flux[i+1][0]-flux[i][0])) ----
    movapd  %xmm10, %xmm12
    mulsd   %xmm2, %xmm12
    movapd  %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movsd   40(%r8), %xmm13
    subsd   (%r8), %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, (%rsp)

    # ---- W[1] (vx), offset 8 ----
    movsd   8(%rsi), %xmm12
    mulsd   %xmm10, %xmm12                  # U0 = rho0*vx0
    mulsd   %xmm2, %xmm12                   # c1*U0
    movsd   8(%rdx), %xmm13
    mulsd   %xmm11, %xmm13                  # Us = rho*vx
    mulsd   %xmm3, %xmm13                   # c2*Us
    addsd   %xmm13, %xmm12
    movsd   48(%r8), %xmm13
    subsd   8(%r8), %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, 8(%rsp)

    # ---- W[2] (vy), offset 16 ----
    movsd   16(%rsi), %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   16(%rdx), %xmm13
    mulsd   %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movsd   56(%r8), %xmm13
    subsd   16(%r8), %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, 16(%rsp)

    # ---- W[3] (vz), offset 24 ----
    movsd   24(%rsi), %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   24(%rdx), %xmm13
    mulsd   %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movsd   64(%r8), %xmm13
    subsd   24(%r8), %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, 24(%rsp)

    # ---- W[4] (energy), offset 32 ----
    movsd   32(%rsi), %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   32(%rdx), %xmm13
    mulsd   %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movsd   72(%r8), %xmm13
    subsd   32(%r8), %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, 32(%rsp)

    # ---- rho' = max(W0, smalldens) ----
    movsd   (%rsp), %xmm12
    maxsd   %xmm5, %xmm12                   # xmm12 = rho'

    # ---- velocities and specific energy ----
    movsd   8(%rsp), %xmm13
    divsd   %xmm12, %xmm13                  # vx'
    movsd   16(%rsp), %xmm14
    divsd   %xmm12, %xmm14                  # vy'
    movsd   24(%rsp), %xmm15
    divsd   %xmm12, %xmm15                  # vz'

    movsd   32(%rsp), %xmm7
    divsd   %xmm12, %xmm7
    maxsd   %xmm6, %xmm7                    # E' = max(W4/rho', smalle)

    # kinetic = 0.5*(vx'^2 + vy'^2 + vz'^2)
    movapd  %xmm13, %xmm0
    mulsd   %xmm13, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm15, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LChalf(%rip), %xmm0

    # e' = max(E' - kinetic, smalle)
    movapd  %xmm7, %xmm1
    subsd   %xmm0, %xmm1
    maxsd   %xmm6, %xmm1                    # xmm1 = e'

    # ---- store s[i] ----
    movsd   %xmm12, 0(%rdx)
    movsd   %xmm13, 8(%rdx)
    movsd   %xmm14, 16(%rdx)
    movsd   %xmm15, 24(%rdx)
    movsd   %xmm7,  32(%rdx)
    movsd   %xmm1,  40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %r8
    decq    %rdi
    jnz     .Lloop

    addq    $40, %rsp
.Lret:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 16
.LCsign:
    .quad 0x8000000000000000, 0             # sign-bit mask for negation
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
