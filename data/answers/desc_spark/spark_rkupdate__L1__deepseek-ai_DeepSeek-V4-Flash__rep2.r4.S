/* spark_rkupdate:
   void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                       double dt, double dx, double c1, double c2, double c3,
                       double smalldens, double smalle)
*/
    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $272, %rsp

    /* Save arguments that are in registers */
    movq  %rdi, -8(%rbp)      # n
    movq  %rsi, -16(%rbp)     # s0
    movq  %rdx, -24(%rbp)     # s
    movq  %rcx, -32(%rbp)     # flux

    /* Store floating-point arguments */
    movsd %xmm0, -40(%rbp)    # dt
    movsd %xmm1, -48(%rbp)    # dx
    movsd %xmm2, -56(%rbp)    # c1
    movsd %xmm3, -64(%rbp)    # c2
    movsd %xmm4, -72(%rbp)    # c3
    movsd %xmm5, -80(%rbp)    # smalldens
    movsd %xmm6, -88(%rbp)    # smalle

    /* Precompute dt/dx */
    movsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)    # dt/dx

    /* Load constants into xmm registers */
    movsd -56(%rbp), %xmm8    # c1
    movsd -64(%rbp), %xmm9    # c2
    movsd -72(%rbp), %xmm10   # c3
    movsd -80(%rbp), %xmm11   # smalldens
    movsd -88(%rbp), %xmm12   # smalle
    movsd -96(%rbp), %xmm13   # dt/dx

    /* Loop counter */
    movq $0, %r10             # i = 0

.Lloop:
    movq -8(%rbp), %rax
    cmpq %rax, %r10
    jge .Ldone

    /* Compute offsets: i*48 bytes per cell */
    movq %r10, %rax
    imulq $48, %rax
    movq %rax, %r11           # offset

    /* Pointers */
    movq -16(%rbp), %r12      # s0
    movq -24(%rbp), %r13      # s
    movq -32(%rbp), %r14      # flux

    /* Load s0 values */
    movsd (%r12,%r11), %xmm0  # rho0
    movsd 8(%r12,%r11), %xmm1 # vx0
    movsd 16(%r12,%r11), %xmm2# vy0
    movsd 24(%r12,%r11), %xmm3# vz0
    movsd 32(%r12,%r11), %xmm4# E0

    /* Compute U0 = [rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0] */
    movapd %xmm0, %xmm14      # save rho0
    mulsd %xmm0, %xmm1        # rho0*vx0
    mulsd %xmm0, %xmm2        # rho0*vy0
    mulsd %xmm0, %xmm3        # rho0*vz0
    mulsd %xmm0, %xmm4        # rho0*E0
    /* Store U0 on stack */
    movsd %xmm14, -104(%rbp)  # U0[0]
    movsd %xmm1, -112(%rbp)   # U0[1]
    movsd %xmm2, -120(%rbp)   # U0[2]
    movsd %xmm3, -128(%rbp)   # U0[3]
    movsd %xmm4, -136(%rbp)   # U0[4]

    /* Load s values */
    movsd (%r13,%r11), %xmm0  # rho
    movsd 8(%r13,%r11), %xmm1 # vx
    movsd 16(%r13,%r11), %xmm2# vy
    movsd 24(%r13,%r11), %xmm3# vz
    movsd 32(%r13,%r11), %xmm4# E

    /* Compute Us = [rho, rho*vx, rho*vy, rho*vz, rho*E] */
    movapd %xmm0, %xmm14      # save rho
    mulsd %xmm0, %xmm1        # rho*vx
    mulsd %xmm0, %xmm2        # rho*vy
    mulsd %xmm0, %xmm3        # rho*vz
    mulsd %xmm0, %xmm4        # rho*E
    /* Store Us on stack */
    movsd %xmm14, -144(%rbp)  # Us[0]
    movsd %xmm1, -152(%rbp)   # Us[1]
    movsd %xmm2, -160(%rbp)   # Us[2]
    movsd %xmm3, -168(%rbp)   # Us[3]
    movsd %xmm4, -176(%rbp)   # Us[4]

    /* Compute flux differences: flux[i+1] - flux[i] */
    /* flux index: i*5 doubles = 40*i bytes */
    movq %r10, %rax
    imulq $40, %rax           # offset in bytes for face i
    leaq (%r14,%rax), %r15    # flux[i]
    leaq 40(%r15), %rcx       # flux[i+1]

    movsd (%rcx), %xmm0
    subsd (%r15), %xmm0       # diff0
    movsd %xmm0, -184(%rbp)

    movsd 8(%rcx), %xmm0
    subsd 8(%r15), %xmm0      # diff1
    movsd %xmm0, -192(%rbp)

    movsd 16(%rcx), %xmm0
    subsd 16(%r15), %xmm0     # diff2
    movsd %xmm0, -200(%rbp)

    movsd 24(%rcx), %xmm0
    subsd 24(%r15), %xmm0     # diff3
    movsd %xmm0, -208(%rbp)

    movsd 32(%rcx), %xmm0
    subsd 32(%r15), %xmm0     # diff4
    movsd %xmm0, -216(%rbp)

    /* Compute W[k] for k=0..4 */
    /* W[0] */
    movsd -104(%rbp), %xmm0   # U0[0]
    mulsd %xmm8, %xmm0        # c1*U0[0]
    movsd -144(%rbp), %xmm1   # Us[0]
    mulsd %xmm9, %xmm1        # c2*Us[0]
    movsd -184(%rbp), %xmm2   # diff0
    mulsd %xmm13, %xmm2       # (dt/dx)*diff0
    movapd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4        # -(dt/dx)*diff0
    mulsd %xmm10, %xmm4       # c3*(-(dt/dx)*diff0)
    addsd %xmm0, %xmm1
    addsd %xmm4, %xmm1
    movsd %xmm1, -224(%rbp)   # W[0]

    /* W[1] */
    movsd -112(%rbp), %xmm0   # U0[1]
    mulsd %xmm8, %xmm0
    movsd -152(%rbp), %xmm1   # Us[1]
    mulsd %xmm9, %xmm1
    movsd -192(%rbp), %xmm2   # diff1
    mulsd %xmm13, %xmm2
    movapd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm0, %xmm1
    addsd %xmm4, %xmm1
    movsd %xmm1, -232(%rbp)   # W[1]

    /* W[2] */
    movsd -120(%rbp), %xmm0   # U0[2]
    mulsd %xmm8, %xmm0
    movsd -160(%rbp), %xmm1   # Us[2]
    mulsd %xmm9, %xmm1
    movsd -200(%rbp), %xmm2   # diff2
    mulsd %xmm13, %xmm2
    movapd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm0, %xmm1
    addsd %xmm4, %xmm1
    movsd %xmm1, -240(%rbp)   # W[2]

    /* W[3] */
    movsd -128(%rbp), %xmm0   # U0[3]
    mulsd %xmm8, %xmm0
    movsd -168(%rbp), %xmm1   # Us[3]
    mulsd %xmm9, %xmm1
    movsd -208(%rbp), %xmm2   # diff3
    mulsd %xmm13, %xmm2
    movapd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm0, %xmm1
    addsd %xmm4, %xmm1
    movsd %xmm1, -248(%rbp)   # W[3]

    /* W[4] */
    movsd -136(%rbp), %xmm0   # U0[4]
    mulsd %xmm8, %xmm0
    movsd -176(%rbp), %xmm1   # Us[4]
    mulsd %xmm9, %xmm1
    movsd -216(%rbp), %xmm2   # diff4
    mulsd %xmm13, %xmm2
    movapd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm0, %xmm1
    addsd %xmm4, %xmm1
    movsd %xmm1, -256(%rbp)   # W[4]

    /* Compute new state */
    /* rho' = max(W[0], smalldens) */
    movsd -224(%rbp), %xmm0
    maxsd %xmm11, %xmm0
    movsd %xmm0, (%r13,%r11)  # store rho'

    /* vx' = W[1]/rho' */
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%r13,%r11)

    /* vy' */
    movsd -240(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%r13,%r11)

    /* vz' */
    movsd -248(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%r13,%r11)

    /* E' = max(W[4]/rho', smalle) */
    movsd -256(%rbp), %xmm1
    divsd %xmm0, %xmm1
    maxsd %xmm12, %xmm1
    movsd %xmm1, 32(%r13,%r11) # store E'

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    movsd 8(%r13,%r11), %xmm2
    mulsd %xmm2, %xmm2        # vx'^2
    movsd 16(%r13,%r11), %xmm3
    mulsd %xmm3, %xmm3        # vy'^2
    addsd %xmm3, %xmm2
    movsd 24(%r13,%r11), %xmm3
    mulsd %xmm3, %xmm3        # vz'^2
    addsd %xmm3, %xmm2        # sum
    mulsd .Lhalf(%rip), %xmm2 # 0.5*sum
    movsd 32(%r13,%r11), %xmm3 # E'
    subsd %xmm2, %xmm3        # E' - 0.5*sum
    maxsd %xmm12, %xmm3       # max with smalle
    movsd %xmm3, 40(%r13,%r11) # store e'

    incq %r10
    jmp .Lloop

.Ldone:
    addq $272, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
.Lfunc_end:
    .size spark_rkupdate, .Lfunc_end - spark_rkupdate

.section .rodata
.Lhalf:
    .double 0.5
