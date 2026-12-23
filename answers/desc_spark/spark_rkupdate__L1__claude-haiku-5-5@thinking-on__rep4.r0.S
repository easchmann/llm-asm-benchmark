    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
# xmm5 = smalldens, xmm6 = smalle

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    subq    $48, %rsp               # scratch: W[0..4] at 0..32(%rsp)

    # xmm8 = fac = -(dt/dx)
    movapd  %xmm0, %xmm8
    divsd   %xmm1, %xmm8
    movabsq $0x8000000000000000, %rax
    movq    %rax, %xmm9
    xorpd   %xmm9, %xmm8

    # xmm10 = 0.5
    movabsq $0x3FE0000000000000, %rax
    movq    %rax, %xmm10

    movq    %rdi, %r8               # loop counter

.Lloop:
    # ---- k = 0 : W[0] ----
    movsd   40(%rcx), %xmm11        # flux[i+1][0]
    subsd   0(%rcx), %xmm11         # - flux[i][0]
    mulsd   %xmm8, %xmm11           # * fac
    mulsd   %xmm4, %xmm11           # * c3   -> c3 term
    movsd   (%rsi), %xmm12          # U0[0] = rho0
    mulsd   %xmm2, %xmm12           # c1*U0[0]
    movsd   (%rdx), %xmm13          # Us[0] = rho
    mulsd   %xmm3, %xmm13           # c2*Us[0]
    addsd   %xmm13, %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, 0(%rsp)

    # ---- k = 1 : W[1] ----
    movsd   48(%rcx), %xmm11
    subsd   8(%rcx), %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   (%rsi), %xmm12          # U0[1] = rho0*vx0
    mulsd   8(%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   (%rdx), %xmm13          # Us[1] = rho*vx
    mulsd   8(%rdx), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, 8(%rsp)

    # ---- k = 2 : W[2] ----
    movsd   56(%rcx), %xmm11
    subsd   16(%rcx), %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   (%rsi), %xmm12          # U0[2] = rho0*vy0
    mulsd   16(%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   (%rdx), %xmm13          # Us[2] = rho*vy
    mulsd   16(%rdx), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, 16(%rsp)

    # ---- k = 3 : W[3] ----
    movsd   64(%rcx), %xmm11
    subsd   24(%rcx), %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   (%rsi), %xmm12          # U0[3] = rho0*vz0
    mulsd   24(%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   (%rdx), %xmm13          # Us[3] = rho*vz
    mulsd   24(%rdx), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, 24(%rsp)

    # ---- k = 4 : W[4] ----
    movsd   72(%rcx), %xmm11
    subsd   32(%rcx), %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   (%rsi), %xmm12          # U0[4] = rho0*E0
    mulsd   32(%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   (%rdx), %xmm13          # Us[4] = rho*E
    mulsd   32(%rdx), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, 32(%rsp)

    # ---- primitive update ----
    movsd   0(%rsp), %xmm0
    maxsd   %xmm5, %xmm0            # rho' = max(W0, smalldens)

    movsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1            # vx' = W1/rho'
    movsd   16(%rsp), %xmm7
    divsd   %xmm0, %xmm7            # vy' = W2/rho'
    movsd   24(%rsp), %xmm9
    divsd   %xmm0, %xmm9            # vz' = W3/rho'

    movsd   32(%rsp), %xmm11
    divsd   %xmm0, %xmm11
    maxsd   %xmm6, %xmm11           # E' = max(W4/rho', smalle)

    # ke = vx'^2 + vy'^2 + vz'^2
    movapd  %xmm1, %xmm12
    mulsd   %xmm1, %xmm12
    movapd  %xmm7, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm12
    mulsd   %xmm10, %xmm12          # 0.5*ke

    movapd  %xmm11, %xmm15
    subsd   %xmm12, %xmm15          # E' - 0.5*ke
    maxsd   %xmm6, %xmm15           # e' = max(..., smalle)

    # ---- store s[i] = (rho', vx', vy', vz', E', e') ----
    movsd   %xmm0, 0(%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm7, 16(%rdx)
    movsd   %xmm9, 24(%rdx)
    movsd   %xmm11, 32(%rdx)
    movsd   %xmm15, 40(%rdx)

    # ---- advance to next cell ----
    addq    $48, %rsi               # s0: 6 doubles per cell
    addq    $48, %rdx               # s : 6 doubles per cell
    addq    $40, %rcx               # flux: 5 doubles per face
    decq    %r8
    jnz     .Lloop

    addq    $48, %rsp
.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
