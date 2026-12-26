    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# System V ABI:
# rdi = n
# rsi = s0
# rdx = s
# rcx = flux
# xmm0 = dt
# xmm1 = dx
# xmm2 = c1
# xmm3 = c2
# xmm4 = c3
# xmm5 = smalldens
# xmm6 = smalle

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save integer args
    movq    %rdi, -8(%rbp)       # n
    movq    %rsi, -16(%rbp)      # s0
    movq    %rdx, -24(%rbp)      # s
    movq    %rcx, -32(%rbp)      # flux

    # Save double args
    movsd   %xmm0, -40(%rbp)     # dt
    movsd   %xmm1, -48(%rbp)     # dx
    movsd   %xmm2, -56(%rbp)     # c1
    movsd   %xmm3, -64(%rbp)     # c2
    movsd   %xmm4, -72(%rbp)     # c3
    movsd   %xmm5, -80(%rbp)     # smalldens
    movsd   %xmm6, -88(%rbp)     # smalle

    # Compute r = dt / dx
    movsd   -40(%rbp), %xmm0
    movsd   -48(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -96(%rbp)     # r
    # Compute -r
    movsd   -96(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, -104(%rbp)    # -r

    # Load 0.5 constant
    movsd   .Lhalf(%rip), %xmm4
    movsd   %xmm4, -112(%rbp)    # store 0.5 on stack for reuse

    # Loop counter i in r12, starting at 0
    xorq    %r12, %r12

.loop_start:
    # Load n
    movq    -8(%rbp), %r13
    cmpq    %r12, %r13
    jge     .loop_end

    # Compute offsets
    # offset6 = 6 * i
    movq    %r12, %r14
    imulq   $6, %r14             # r14 = 6*i

    # a = s0 + 6*i
    movq    -16(%rbp), %rbx
    leaq    (%rbx, %r14), %rbx   # rbx = a

    # b = s + 6*i
    movq    -24(%rbp), %r15
    leaq    (%r15, %r14), %r15   # r15 = b

    # offset5i = 5 * i
    movq    %r12, %r14
    imulq   $5, %r14             # r14 = 5*i

    # fl = flux + 5*i
    movq    -32(%rbp), %rax
    leaq    (%rax, %r14), %rax   # rax = fl

    # fr = flux + 5*(i+1) = flux + 5*i + 5
    addq    $5, %r14             # r14 = 5*i + 5
    movq    -32(%rbp), %rcx
    leaq    (%rcx, %r14), %rcx   # rcx = fr

    # Load constants into XMM registers for reuse
    movsd   -56(%rbp), %xmm10    # c1
    movsd   -64(%rbp), %xmm11    # c2
    movsd   -72(%rbp), %xmm12    # c3
    movsd   -104(%rbp), %xmm13   # -r

    # Compute u[0] = c1*u0[0] + c2*us[0] + c3*(-r)*(fr[0]-fl[0])
    # u0[0] = a[0], us[0] = b[0]
    movsd   0(%rax), %xmm0       # fl[0]
    movsd   0(%rcx), %xmm1       # fr[0]
    subsd   %xmm0, %xmm1         # fr[0]-fl[0]
    mulsd   %xmm13, %xmm1        # -r*(fr[0]-fl[0])
    mulsd   %xmm12, %xmm1        # c3 * term

    movsd   0(%rbx), %xmm2       # u0[0] = a[0]
    mulsd   %xmm10, %xmm2        # c1 * u0[0]

    movsd   0(%r15), %xmm3       # us[0] = b[0]
    mulsd   %xmm11, %xmm3        # c2 * us[0]

    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -120(%rbp)    # u[0]

    # Compute u[1]
    movsd   8(%rax), %xmm0       # fl[1]
    movsd   8(%rcx), %xmm1       # fr[1]
    subsd   %xmm0, %xmm1         # fr[1]-fl[1]
    mulsd   %xmm13, %xmm1        # -r*(fr[1]-fl[1])
    mulsd   %xmm12, %xmm1        # c3 * term

    movsd   0(%rbx), %xmm2
    mulsd   8(%rbx), %xmm2       # u0[1] = a[0]*a[1]
    mulsd   %xmm10, %xmm2        # c1 * u0[1]

    movsd   0(%r15), %xmm3
    mulsd   8(%r15), %xmm3       # us[1] = b[0]*b[1]
    mulsd   %xmm11, %xmm3        # c2 * us[1]

    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -128(%rbp)    # u[1]

    # Compute u[2]
    movsd   16(%rax), %xmm0
    movsd   16(%rcx), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1

    movsd   0(%rbx), %xmm2
    mulsd   16(%rbx), %xmm2
    mulsd   %xmm10, %xmm2

    movsd   0(%r15), %xmm3
    mulsd   16(%r15), %xmm3
    mulsd   %xmm11, %xmm3

    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -136(%rbp)    # u[2]

    # Compute u[3]
    movsd   24(%rax), %xmm0
    movsd   24(%rcx), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1

    movsd   0(%rbx), %xmm2
    mulsd   24(%rbx), %xmm2
    mulsd   %xmm10, %xmm2

    movsd   0(%r15), %xmm3
    mulsd   24(%r15), %xmm3
    mulsd   %xmm11, %xmm3

    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -144(%rbp)    # u[3]

    # Compute u[4]
    movsd   32(%rax), %xmm0
    movsd   32(%rcx), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1

    movsd   0(%rbx), %xmm2
    mulsd   32(%rbx), %xmm2
    mulsd   %xmm10, %xmm2

    movsd   0(%r15), %xmm3
    mulsd   32(%r15), %xmm3
    mulsd   %xmm11, %xmm3

    addsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -152(%rbp)    # u[4]

    # rho = max(u[0], smalldens)
    movsd   -120(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -160(%rbp)    # rho

    # vx = u[1] / rho
    movsd   -128(%rbp), %xmm1
    movsd   -160(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -168(%rbp)    # vx

    # vy = u[2] / rho
    movsd   -136(%rbp), %xmm1
    movsd   -160(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -176(%rbp)    # vy

    # vz = u[3] / rho
    movsd   -144(%rbp), %xmm1
    movsd   -160(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -184(%rbp)    # vz

    # e = u[4] / rho
    movsd   -152(%rbp), %xmm1
    movsd   -160(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    # e = max(e, smalle)
    movsd   -88(%rbp), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, -192(%rbp)    # e

    # Compute 0.5*(vx^2 + vy^2 + vz^2)
    movsd   -168(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   -176(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -184(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2

    # Load 0.5 constant
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm2

    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd   -192(%rbp), %xmm3
    subsd   %xmm2, %xmm3

    # b[EINT] = max(ei, smalle)
    movsd   -88(%rbp), %xmm2
    maxsd   %xmm2, %xmm3
    movsd   %xmm3, -200(%rbp)    # eint_clamped

    # Store results to b
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)       # b[0] = rho
    movsd   -168(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)       # b[1] = vx
    movsd   -176(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)      # b[2] = vy
    movsd   -184(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)      # b[3] = vz
    movsd   -192(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)      # b[4] = e
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, 40(%r15)      # b[5] = eint_clamped

    # Increment i
    incq    %r12
    jmp     .loop_start

.loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate
