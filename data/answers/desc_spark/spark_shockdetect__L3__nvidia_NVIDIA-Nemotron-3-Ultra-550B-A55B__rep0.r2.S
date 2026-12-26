.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    .cfi_startproc
    # System V AMD64 calling convention:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = tiny (double)
    # rdx = shock (long*)
    push %rbx                     # save callee-saved rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    push %r12                     # save callee-saved r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24

    mov %rsi, %rbx                # rbx = q
    mov %rdx, %r12                # r12 = shock
    movq %xmm0, %xmm1             # xmm1 = tiny
    mov %rdi, %rcx                # rcx = n
    test %rcx, %rcx
    je .Lend

    # constant -0.2
    movabs $0xbfc999999999999a, %rax
    movq %rax, %xmm2              # xmm2 = -0.2

    # r9 will point to the density of cell i (0 <= i < n)
    # cell 0 is at q + 7*8 = q + 56
    lea 56(%rbx), %r9             # r9 = &cell_0.density

.Lloop:
    # ==========================================
    # Load pressures: p_im1, p_i, p_ip1
    # pressure offset = 32 (4th double, index 4)
    vmovsd -24(%r9), %xmm4        # p_im1  (cell i-1: r9-56+32 = r9-24)
    vmovsd 32(%r9), %xmm5         # p_i
    vmovsd 88(%r9), %xmm6         # p_ip1  (cell i+1: r9+56+32 = r9+88)

    # diff = |p_ip1 - p_im1| = max(p_im1, p_ip1) - min(p_im1, p_ip1)
    vmaxsd %xmm4, %xmm6, %xmm7    # xmm7 = max(p_im1, p_ip1)
    vminsd %xmm4, %xmm6, %xmm8    # xmm8 = min(p_im1, p_ip1)
    vsubsd %xmm8, %xmm7, %xmm7    # xmm7 = diff

    # min_p = min(p_im1, p_i, p_ip1)
    vminsd %xmm4, %xmm5, %xmm8    # xmm8 = min(p_im1, p_i)
    vminsd %xmm8, %xmm6, %xmm8    # xmm8 = min_p

    # Condition 1: diff >= min_p  (i.e., not less than)
    vcmpsd $5, %xmm7, %xmm8, %xmm8   # GE -> mask in xmm8 (all 1s if true)
    vmovq %xmm8, %rax                # rax = 0 or -1

    # ==========================================
    # Load x-velocities: u_im1, u_ip1
    # x-velocity offset = 8 (index 1)
    vmovsd -48(%r9), %xmm9        # u_im1  (r9-56+8 = r9-48)
    vmovsd 64(%r9), %xmm10        # u_ip1  (r9+56+8 = r9+64)

    # Load densities: rho_im1, rho_i, rho_ip1
    # density offset = 0
    vmovsd -56(%r9), %xmm11       # rho_im1
    vmovsd (%r9), %xmm12          # rho_i
    vmovsd 56(%r9), %xmm13        # rho_ip1

    # Load gammas: gam_im1, gam_i, gam_ip1
    # gamma offset = 40 (index 5)
    vmovsd -16(%r9), %xmm14       # gam_im1  (r9-56+40 = r9-16)
    vmovsd 40(%r9), %xmm15        # gam_i
    # need another register for gam_ip1, use xmm0 (free after tiny copy)
    vmovsd 96(%r9), %xmm0         # gam_ip1  (r9+56+40 = r9+96)

    # ==========================================
    # Sound speeds: c = sqrt(gamma * pressure / max(density, tiny))
    # max density with tiny
    vmaxsd %xmm1, %xmm11, %xmm11  # rho_im1 = max(rho_im1, tiny)
    vmaxsd %xmm1, %xmm12, %xmm12  # rho_i   = max(rho_i, tiny)
    vmaxsd %xmm1, %xmm13, %xmm13  # rho_ip1 = max(rho_ip1, tiny)

    # gamma * pressure
    vmulsd %xmm4, %xmm14, %xmm14  # gam_im1 * p_im1
    vmulsd %xmm5, %xmm15, %xmm15  # gam_i   * p_i
    vmulsd %xmm6, %xmm0, %xmm0    # gam_ip1 * p_ip1

    # divide by density
    vdivsd %xmm11, %xmm14, %xmm14
    vdivsd %xmm12, %xmm15, %xmm15
    vdivsd %xmm13, %xmm0, %xmm0

    # sqrt
    sqrtsd %xmm14, %xmm14         # c_im1
    sqrtsd %xmm15, %xmm15         # c_i
    sqrtsd %xmm0, %xmm0           # c_ip1

    # min_c = min(c_im1, c_i, c_ip1)
    vminsd %xmm14, %xmm15, %xmm14
    vminsd %xmm14, %xmm0, %xmm14  # xmm14 = min_c

    # threshold = -0.2 * min_c
    vmulsd %xmm2, %xmm14, %xmm14  # xmm14 = -0.2 * min_c

    # u_diff = u_ip1 - u_im1
    vsubsd %xmm9, %xmm10, %xmm9   # xmm9 = u_ip1 - u_im1

    # Condition 2: u_diff <= -0.2 * min_c  (LE)
    vcmpsd $2, %xmm9, %xmm14, %xmm9   # LE -> mask in xmm9
    vmovq %xmm9, %r11                  # r11 = 0 or -1

    # ==========================================
    # Combine conditions: shock[i] = 1 if both true else 0
    and %r11, %rax
    neg %rax                          # 1 if both true, else 0
    mov %rax, (%r12)                  # store shock[i]

    # Next iteration
    add $8, %r12
    add $56, %r9
    dec %rcx
    jne .Lloop

.Lend:
    pop %r12
    pop %rbx
    ret
    .cfi_endproc
.size spark_shockdetect, .-spark_shockdetect
