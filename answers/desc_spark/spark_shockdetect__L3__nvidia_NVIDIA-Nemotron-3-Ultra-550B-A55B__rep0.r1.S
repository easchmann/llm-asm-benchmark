.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    .cfi_startproc
    push %rbx                     # save callee-saved rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    mov %rsi, %rbx                # rbx = q
    mov %rdx, %r8                 # r8 = shock
    movq %xmm0, %xmm1             # xmm1 = tiny
    mov %rdi, %rcx                # rcx = n
    test %rcx, %rcx
    je .Lend

    # constant -0.2
    movabs $0xbfc999999999999a, %rax
    movq %rax, %xmm2              # xmm2 = -0.2

    lea 56(%rbx), %r9             # r9 = &q[7] (cell 0)
    mov %r8, %r10                 # r10 = shock pointer

.Lloop:
    # Load pressures (offset 32)
    vmovsd -24(%r9), %xmm4        # p_im1
    vmovsd 32(%r9), %xmm5         # p_i
    vmovsd 88(%r9), %xmm6         # p_ip1

    # diff = |p_ip1 - p_im1| = max(p_im1, p_ip1) - min(p_im1, p_ip1)
    vmaxsd %xmm4, %xmm6, %xmm7
    vminsd %xmm4, %xmm6, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7    # xmm7 = diff

    # min_p = min(p_im1, p_i, p_ip1)
    vminsd %xmm4, %xmm5, %xmm8
    vminsd %xmm8, %xmm6, %xmm8    # xmm8 = min_p

    # Condition1: diff >= min_p
    vcmpsd $5, %xmm7, %xmm8, %xmm8   # GE -> mask in xmm8
    vmovq %xmm8, %rax                # rax = 0 or -1

    # Load x-velocities (offset 8)
    vmovsd -48(%r9), %xmm7        # u_im1
    vmovsd 64(%r9), %xmm8         # u_ip1

    # Load densities (offset 0)
    vmovsd -56(%r9), %xmm9        # den_im1
    vmovsd (%r9), %xmm10          # den_i
    vmovsd 56(%r9), %xmm11        # den_ip1

    # Load gammas (offset 40)
    vmovsd -16(%r9), %xmm12       # gam_im1
    vmovsd 40(%r9), %xmm13        # gam_i
    vmovsd 96(%r9), %xmm14        # gam_ip1

    # Sound speeds: c = sqrt(gamma * pressure / max(density, tiny))
    vmaxsd %xmm1, %xmm9, %xmm9
    vmaxsd %xmm1, %xmm10, %xmm10
    vmaxsd %xmm1, %xmm11, %xmm11

    vmulsd %xmm4, %xmm12, %xmm12  # gam_im1 * p_im1
    vmulsd %xmm5, %xmm13, %xmm13  # gam_i * p_i
    vmulsd %xmm6, %xmm14, %xmm14  # gam_ip1 * p_ip1

    vdivsd %xmm9, %xmm12, %xmm12
    vdivsd %xmm10, %xmm13, %xmm13
    vdivsd %xmm11, %xmm14, %xmm14

    sqrtsd %xmm12, %xmm12         # sqrt for c_im1
    sqrtsd %xmm13, %xmm13         # sqrt for c_i
    sqrtsd %xmm14, %xmm14         # sqrt for c_ip1

    # min_c = min(c_im1, c_i, c_ip1)
    vminsd %xmm12, %xmm13, %xmm15
    vminsd %xmm15, %xmm14, %xmm15

    # -0.2 * min_c
    vmulsd %xmm2, %xmm15, %xmm15

    # u_ip1 - u_im1
    vsubsd %xmm7, %xmm8, %xmm7    # xmm7 = u_diff

    # Condition2: u_diff <= -0.2 * min_c
    vcmpsd $2, %xmm7, %xmm15, %xmm7   # LE -> mask in xmm7
    vmovq %xmm7, %r11                 # r11 = 0 or -1

    # Combine conditions
    and %r11, %rax
    neg %rax                          # 1 if both true, else 0
    mov %rax, (%r10)                  # store shock[i]

    # Next iteration
    add $8, %r10
    add $56, %r9
    dec %rcx
    jne .Lloop

.Lend:
    pop %rbx
    ret
    .cfi_endproc
.size spark_shockdetect, .-spark_shockdetect
