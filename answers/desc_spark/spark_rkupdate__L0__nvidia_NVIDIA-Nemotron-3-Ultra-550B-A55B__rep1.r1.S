.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n
    #   rsi = s0
    #   rdx = s
    #   rcx = flux
    #   xmm0 = dt
    #   xmm1 = dx
    #   xmm2 = c1
    #   xmm3 = c2
    #   xmm4 = c3
    #   xmm5 = smalldens
    #   xmm6 = smalle

    # Compute r = dt / dx
    divsd   %xmm1, %xmm0          # xmm0 = r
    # Load 0.5 into xmm1
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm1           # xmm1 = 0.5

    # Constants now:
    # xmm0 = r
    # xmm1 = 0.5
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle

    # Flux pointers
    mov     %rcx, %r8             # r8 = fl
    lea     40(%rcx), %r9         # r9 = fr

    # Stack space for u[5] (40 bytes) + padding to 48 for alignment
    sub     $48, %rsp

    # Loop
    test    %rdi, %rdi
    jle     .Lend

.Lloop:
    # Load a0 (density from s0) and b0 (density from s)
    movsd   (%rsi), %xmm7         # a0
    movsd   (%rdx), %xmm8         # b0

    # Component 0: density
    movsd   (%r8), %xmm9          # fl0
    movsd   (%r9), %xmm10         # fr0
    subsd   %xmm10, %xmm9         # fl0 - fr0
    mulsd   %xmm0, %xmm9          # r*(fl0-fr0)
    mulsd   %xmm4, %xmm9          # c3 * r*(fl0-fr0)
    movapd  %xmm7, %xmm11         # u0 = a0
    movapd  %xmm8, %xmm12         # us = b0
    mulsd   %xmm2, %xmm11         # c1*u0
    mulsd   %xmm3, %xmm12         # c2*us
    addsd   %xmm12, %xmm11        # c1*u0 + c2*us
    addsd   %xmm9, %xmm11         # + c3_term
    movsd   %xmm11, (%rsp)        # u[0]

    # Component 1: x-momentum
    movsd   8(%rsi), %xmm9        # a1
    movsd   8(%rdx), %xmm10       # b1
    movsd   8(%r8), %xmm11        # fl1
    movsd   8(%r9), %xmm12        # fr1
    mulsd   %xmm7, %xmm9          # u0 = a0*a1
    mulsd   %xmm8, %xmm10         # us = b0*b1
    subsd   %xmm12, %xmm11        # fl1 - fr1
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11         # c3_term
    mulsd   %xmm2, %xmm9          # c1*u0
    mulsd   %xmm3, %xmm10         # c2*us
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    movsd   %xmm9, 8(%rsp)        # u[1]

    # Component 2: y-momentum
    movsd   16(%rsi), %xmm9       # a2
    movsd   16(%rdx), %xmm10      # b2
    movsd   16(%r8), %xmm11       # fl2
    movsd   16(%r9), %xmm12       # fr2
    mulsd   %xmm7, %xmm9
    mulsd   %xmm8, %xmm10
    subsd   %xmm12, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    movsd   %xmm9, 16(%rsp)       # u[2]

    # Component 3: z-momentum
    movsd   24(%rsi), %xmm9       # a3
    movsd   24(%rdx), %xmm10      # b3
    movsd   24(%r8), %xmm11       # fl3
    movsd   24(%r9), %xmm12       # fr3
    mulsd   %xmm7, %xmm9
    mulsd   %xmm8, %xmm10
    subsd   %xmm12, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    movsd   %xmm9, 24(%rsp)       # u[3]

    # Component 4: energy
    movsd   32(%rsi), %xmm9       # a4
    movsd   32(%rdx), %xmm10      # b4
    movsd   32(%r8), %xmm11       # fl4
    movsd   32(%r9), %xmm12       # fr4
    mulsd   %xmm7, %xmm9
    mulsd   %xmm8, %xmm10
    subsd   %xmm12, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    movsd   %xmm9, 32(%rsp)       # u[4]

    # Load u[0..4] from stack
    movsd   (%rsp), %xmm9         # u0
    movsd   8(%rsp), %xmm10       # u1
    movsd   16(%rsp), %xmm11      # u2
    movsd   24(%rsp), %xmm12      # u3
    movsd   32(%rsp), %xmm13      # u4

    # rho = max(u0, smalldens)
    movapd  %xmm9, %xmm14         # rho = u0
    maxsd   %xmm5, %xmm14         # rho = max(rho, smalldens)

    # vx = u1/rho, vy = u2/rho, vz = u3/rho, e = u4/rho
    divsd   %xmm14, %xmm10        # vx
    divsd   %xmm14, %xmm11        # vy
    divsd   %xmm14, %xmm12        # vz
    divsd   %xmm14, %xmm13        # e

    # e = max(e, smalle)
    maxsd   %xmm6, %xmm13         # e = max(e, smalle)

    # Copy velocities and e for squaring
    movapd  %xmm10, %xmm7         # vx copy
    movapd  %xmm11, %xmm8         # vy copy
    movapd  %xmm12, %xmm9         # vz copy
    movapd  %xmm13, %xmm15        # e copy

    # Square copies
    mulsd   %xmm7, %xmm7          # vx^2
    mulsd   %xmm8, %xmm8          # vy^2
    mulsd   %xmm9, %xmm9          # vz^2
    addsd   %xmm8, %xmm7          # vx^2+vy^2
    addsd   %xmm9, %xmm7          # +vz^2
    mulsd   %xmm1, %xmm7          # 0.5 * sum

    # ei = e - 0.5*sum
    subsd   %xmm7, %xmm15         # ei = e - 0.5*sum
    maxsd   %xmm6, %xmm15         # ei = max(ei, smalle)

    # Store results to s
    movsd   %xmm14, (%rdx)        # rho
    movsd   %xmm10, 8(%rdx)       # vx
    movsd   %xmm11, 16(%rdx)      # vy
    movsd   %xmm12, 24(%rdx)      # vz
    movsd   %xmm13, 32(%rdx)      # e
    movsd   %xmm15, 40(%rdx)      # ei

    # Advance pointers
    add     $48, %rsi             # s0 += 6*8
    add     $48, %rdx             # s  += 6*8
    add     $40, %r8              # fl += 5*8
    add     $40, %r9              # fr += 5*8

    dec     %rdi
    jnz     .Lloop

.Lend:
    add     $48, %rsp
    ret

.size spark_rkupdate, .-spark_rkupdate
