# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args: n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
# Double args (SSE): dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4,
#                     smalldens -> xmm5, smalle -> xmm6

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    # Reserve local stack space for scalar constants (8-byte aligned slots)
    subq    $64, %rsp
    # Layout:
    # 0:  negdtdx
    # 8:  c1
    # 16: c2
    # 24: c3
    # 32: smalldens
    # 40: smalle

    divsd   %xmm1, %xmm0       # xmm0 = dt/dx
    xorpd   %xmm7, %xmm7
    subsd   %xmm0, %xmm7       # xmm7 = -(dt/dx)
    movsd   %xmm7, 0(%rsp)

    movsd   %xmm2, 8(%rsp)
    movsd   %xmm3, 16(%rsp)
    movsd   %xmm4, 24(%rsp)
    movsd   %xmm5, 32(%rsp)
    movsd   %xmm6, 40(%rsp)

    movq    %rsi, %r12         # s0
    movq    %rdx, %r13         # s
    movq    %rcx, %r14         # flux
    movq    %rdi, %r15         # n

    xorq    %rbx, %rbx         # i = 0

.Lloop:
    movq    %rbx, %rax
    imulq   $48, %rax, %r8
    leaq    (%r12,%r8), %r9    # &s0[i]
    leaq    (%r13,%r8), %r10   # &s[i]

    movq    %rbx, %rax
    imulq   $40, %rax, %r11
    leaq    (%r14,%r11), %rax  # &flux[i]
    leaq    40(%rax), %rbp     # &flux[i+1]

    # ---- Load s0 cell ----
    movsd   0(%r9),  %xmm0     # rho0
    movsd   8(%r9),  %xmm1     # vx0
    movsd   16(%r9), %xmm2     # vy0
    movsd   24(%r9), %xmm3     # vz0
    movsd   32(%r9), %xmm4     # E0

    # ---- Load s cell ----
    movsd   0(%r10),  %xmm5    # rho
    movsd   8(%r10),  %xmm6    # vx
    movsd   16(%r10), %xmm8    # vy
    movsd   24(%r10), %xmm9    # vz
    movsd   32(%r10), %xmm10   # E

    # ---- Build U0 (k=1..4), keep U0_0=rho0 in xmm0 ----
    mulsd   %xmm0, %xmm1       # U0_1 = rho0*vx0
    mulsd   %xmm0, %xmm2       # U0_2 = rho0*vy0
    mulsd   %xmm0, %xmm3       # U0_3 = rho0*vz0
    mulsd   %xmm0, %xmm4       # U0_4 = rho0*E0

    # ---- Build Us (k=1..4), keep Us_0=rho in xmm5 ----
    mulsd   %xmm5, %xmm6       # Us_1 = rho*vx
    mulsd   %xmm5, %xmm8       # Us_2 = rho*vy
    mulsd   %xmm5, %xmm9       # Us_3 = rho*vz
    mulsd   %xmm5, %xmm10      # Us_4 = rho*E

    # Now:
    # U0: xmm0(k0), xmm1(k1), xmm2(k2), xmm3(k3), xmm4(k4)
    # Us: xmm5(k0), xmm6(k1), xmm8(k2), xmm9(k3), xmm10(k4)

    movsd   8(%rsp), %xmm11    # c1
    movsd   16(%rsp), %xmm12   # c2
    movsd   24(%rsp), %xmm13   # c3
    movsd   0(%rsp), %xmm14    # negdtdx

    # ---- k = 0 ----
    mulsd   %xmm11, %xmm0      # c1*U0_0
    mulsd   %xmm12, %xmm5      # c2*Us_0
    addsd   %xmm5, %xmm0
    movsd   0(%rax), %xmm15    # flux[i].0
    movsd   0(%rbp), %xmm7     # flux[i+1].0
    subsd   %xmm15, %xmm7      # diff
    mulsd   %xmm14, %xmm7      # *negdtdx
    mulsd   %xmm13, %xmm7      # *c3
    addsd   %xmm7, %xmm0       # xmm0 = W0

    # ---- k = 1 ----
    mulsd   %xmm11, %xmm1
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm1
    movsd   8(%rax), %xmm15
    movsd   8(%rbp), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm14, %xmm7
    mulsd   %xmm13, %xmm7
    addsd   %xmm7, %xmm1        # xmm1 = W1

    # ---- k = 2 ----
    mulsd   %xmm11, %xmm2
    mulsd   %xmm12, %xmm8
    addsd   %xmm8, %xmm2
    movsd   16(%rax), %xmm15
    movsd   16(%rbp), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm14, %xmm7
    mulsd   %xmm13, %xmm7
    addsd   %xmm7, %xmm2         # xmm2 = W2

    # ---- k = 3 ----
    mulsd   %xmm11, %xmm3
    mulsd   %xmm12, %xmm9
    addsd   %xmm9, %xmm3
    movsd   24(%rax), %xmm15
    movsd   24(%rbp), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm14, %xmm7
    mulsd   %xmm13, %xmm7
    addsd   %xmm7, %xmm3          # xmm3 = W3

    # ---- k = 4 ----
    mulsd   %xmm11, %xmm4
    mulsd   %xmm12, %xmm10
    addsd   %xmm10, %xmm4
    movsd   32(%rax), %xmm15
    movsd   32(%rbp), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm14, %xmm7
    mulsd   %xmm13, %xmm7
    addsd   %xmm7, %xmm4           # xmm4 = W4

    # ---- rho' = max(W0, smalldens) ----
    movsd   32(%rsp), %xmm15       # smalldens
    maxsd   %xmm15, %xmm0          # xmm0 = rho'

    # ---- vx', vy', vz' ----
    divsd   %xmm0, %xmm1           # vx'
    divsd   %xmm0, %xmm2           # vy'
    divsd   %xmm0, %xmm3           # vz'

    # ---- E' = max(W4/rho', smalle) ----
    divsd   %xmm0, %xmm4
    movsd   40(%rsp), %xmm15       # smalle
    maxsd   %xmm15, %xmm4          # xmm4 = E'

    # ---- kinetic = 0.5*(vx'^2+vy'^2+vz'^2) ----
    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5           # vx'^2
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6           # vy'^2
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6           # vz'^2
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm0           # (no-op placeholder removed)

    # Multiply kinetic sum by 0.5 using addsd trick: 0.5*x = x*0.5
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm6, %xmm5            # xmm5 = kinetic

    # e' = max(E' - kinetic, smalle)
    movsd   %xmm4, %xmm7
    subsd   %xmm5, %xmm7
    movsd   40(%rsp), %xmm15
    maxsd   %xmm15, %xmm7           # xmm7 = e'

    # ---- Store results into s[i] ----
    movsd   %xmm0, 0(%r10)          # rho'
    movsd   %xmm1, 8(%r10)          # vx'
    movsd   %xmm2, 16(%r10)         # vy'
    movsd   %xmm3, 24(%r10)         # vz'
    movsd   %xmm4, 32(%r10)         # E'
    movsd   %xmm7, 40(%r10)         # e'

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lloop

    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000   # 0.5
