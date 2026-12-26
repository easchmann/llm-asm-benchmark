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

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $112, %rsp

    # Save callee-saved registers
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
    imull   $6, %r14             # r14 = 6*i

    # a = s0 + 6*i
    movq    -16(%rbp), %rbx
    leaq    (%rbx, %r14), %rbx   # rbx = a

    # b = s + 6*i
    movq    -24(%rbp), %r15
    leaq    (%r15, %r14), %r15   # r15 = b

    # offset5i = 5 * i
    movq    %r12, %r14
    imull   $5, %r14             # r14 = 5*i

    # fl = flux + 5*i
    movq    -32(%rbp), %rax
    leaq    (%rax, %r14), %rax   # rax = fl

    # fr = flux + 5*(i+1) = flux + 5*i + 5
    addq    $5, %r14             # r14 = 5*i + 5
    movq    -32(%rbp), %rcx
    leaq    (%rcx, %r14), %rcx   # rcx = fr

    # Now compute u0[0..4] and us[0..4]
    # u0[0] = a[0]
    movsd   0(%rbx), %xmm0       # a[0]
    # u0[1] = a[0] * a[1]
    movsd   0(%rbx), %xmm1
    mulsd   8(%rbx), %xmm1
    # u0[2] = a[0] * a[2]
    movsd   0(%rbx), %xmm2
    mulsd   16(%rbx), %xmm2
    # u0[3] = a[0] * a[3]
    movsd   0(%rbx), %xmm3
    mulsd   24(%rbx), %xmm3
    # u0[4] = a[0] * a[4]
    movsd   0(%rbx), %xmm4
    mulsd   32(%rbx), %xmm4

    # us[0] = b[0]
    movsd   0(%r15), %xmm5       # b[0]
    # us[1] = b[0] * b[1]
    movsd   0(%r15), %xmm6
    mulsd   8(%r15), %xmm6
    # us[2] = b[0] * b[2]
    movsd   0(%r15), %xmm7
    mulsd   16(%r15), %xmm7
    # us[3] = b[0] * b[3]
    movsd   0(%r15), %xmm8
    mulsd   24(%r15), %xmm8
    # us[4] = b[0] * b[4]
    movsd   0(%r15), %xmm9
    mulsd   32(%r15), %xmm9

    # Load constants
    movsd   -56(%rbp), %xmm10    # c1
    movsd   -64(%rbp), %xmm11    # c2
    movsd   -72(%rbp), %xmm12    # c3
    movsd   -104(%rbp), %xmm13   # -r

    # Compute u[0] = c1*u0[0] + c2*us[0] + c3*(-r)*(fr[0]-fl[0])
    movsd   0(%rax), %xmm14      # fl[0]
    movsd   0(%rcx), %xmm0       # fr[0]
    subsd   %xmm14, %xmm0        # fr[0]-fl[0]
    mulsd   %xmm13, %xmm0        # -r*(fr[0]-fl[0])
    movsd   %xmm0, %xmm0
    # c1*u0[0]
    movsd   -56(%rbp), %xmm1
    mulsd   0(%rbx), %xmm1       # c1 * a[0] = c1 * u0[0]
    # c2*us[0]
    movsd   -64(%rbp), %xmm2
    mulsd   0(%r15), %xmm2       # c2 * b[0] = c2 * us[0]
    # c3*term
    movsd   -72(%rbp), %xmm3
    movsd   %xmm0, %xmm4
    mulsd   %xmm4, %xmm3         # c3 * term
    # Sum
    addsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -12(%rbp)     # u[0]

    # Compute u[1]
    movsd   8(%rax), %xmm14      # fl[1]
    movsd   8(%rcx), %xmm0       # fr[1]
    subsd   %xmm14, %xmm0
    mulsd   %xmm13, %xmm0        # -r*(fr[1]-fl[1])
    # c1*u0[1]
    movsd   -56(%rbp), %xmm1
    movsd   0(%rbx), %xmm2
    mulsd   8(%rbx), %xmm2
    mulsd   %xmm2, %xmm1
    # c2*us[1]
    movsd   -64(%rbp), %xmm3
    movsd   0(%r15), %xmm4
    mulsd   8(%r15), %xmm4
    mulsd   %xmm4, %xmm3
    # c3*term
    movsd   -72(%rbp), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm1
    addsd   %xmm3, %xmm1
    movsd   %xmm1, -20(%rbp)     # u[1]

    # Compute u[2]
    movsd   16(%rax), %xmm14
    movsd   16(%rcx), %xmm0
    subsd   %xmm14, %xmm0
    mulsd   %xmm13, %xmm0
    movsd   -56(%rbp), %xmm1
    movsd   0(%rbx), %xmm2
    mulsd   16(%rbx), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -64(%rbp), %xmm3
    movsd   0(%r15), %xmm4
    mulsd   16(%r15), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -72(%rbp), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm1
    addsd   %xmm3, %xmm1
    movsd   %xmm1, -28(%rbp)     # u[2]

    # Compute u[3]
    movsd   24(%rax), %xmm14
    movsd   24(%rcx), %xmm0
    subsd   %xmm14, %xmm0
    mulsd   %xmm13, %xmm0
    movsd   -56(%rbp), %xmm1
    movsd   0(%rbx), %xmm2
    mulsd   24(%rbx), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -64(%rbp), %xmm3
    movsd   0(%r15), %xmm4
    mulsd   24(%r15), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -72(%rbp), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm1
    addsd   %xmm3, %xmm1
    movsd   %xmm1, -36(%rbp)     # u[3]

    # Compute u[4]
    movsd   32(%rax), %xmm14
    movsd   32(%rcx), %xmm0
    subsd   %xmm14, %xmm0
    mulsd   %xmm13, %xmm0
    movsd   -56(%rbp), %xmm1
    movsd   0(%rbx), %xmm2
    mulsd   32(%rbx), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -64(%rbp), %xmm3
    movsd   0(%r15), %xmm4
    mulsd   32(%r15), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -72(%rbp), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm1
    addsd   %xmm3, %xmm1
    movsd   %xmm1, -44(%rbp)     # u[4]

    # rho = max(u[0], smalldens)
    movsd   -12(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -52(%rbp)     # rho

    # vx = u[1] / rho
    movsd   -20(%rbp), %xmm1
    movsd   -52(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -60(%rbp)     # vx

    # vy = u[2] / rho
    movsd   -28(%rbp), %xmm1
    movsd   -52(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -68(%rbp)     # vy

    # vz = u[3] / rho
    movsd   -36(%rbp), %xmm1
    movsd   -52(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -76(%rbp)     # vz

    # e = u[4] / rho
    movsd   -44(%rbp), %xmm1
    movsd   -52(%rbp), %xmm0
    divsd   %xmm0, %xmm1
    # e = max(e, smalle)
    movsd   -88(%rbp), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, -84(%rbp)     # e

    # Compute 0.5*(vx^2 + vy^2 + vz^2)
    movsd   -60(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   -68(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -76(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    # Multiply by 0.5
    movsd   $0.5, %xmm3
    mulsd   %xmm3, %xmm2

    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd   -84(%rbp), %xmm3
    subsd   %xmm2, %xmm3

    # b[EINT] = max(ei, smalle)
    movsd   -88(%rbp), %xmm2
    maxsd   %xmm2, %xmm3
    movsd   %xmm3, -92(%rbp)     # eint_clamped

    # Store results to b
    movsd   -52(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)       # b[0] = rho
    movsd   -60(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)       # b[1] = vx
    movsd   -68(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)      # b[2] = vy
    movsd   -76(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)      # b[3] = vz
    movsd   -84(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)      # b[4] = e
    movsd   -92(%rbp), %xmm0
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
    addq    $112, %rsp
    popq    %rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate
