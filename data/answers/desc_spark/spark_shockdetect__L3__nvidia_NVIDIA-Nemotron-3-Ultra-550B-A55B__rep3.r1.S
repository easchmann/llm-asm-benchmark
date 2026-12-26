.section .rodata
.align 16
const_minus_0_2:
    .double -0.2

.section .text
.global spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock

    vmovapd %xmm0, %xmm14           # save tiny
    vmovsd const_minus_0_2(%rip), %xmm15   # load -0.2

    # Initialize pointers to cells -1, 0, 1
    movq %rsi, %r9                  # q (cell -1)
    leaq 56(%rsi), %r10             # q + 56 (cell 0)
    leaq 112(%rsi), %r11            # q + 112 (cell 1)

    testq %rdi, %rdi
    jz .Lend

.Lloop:
    # Load cell i-1 (r9)
    vmovsd 0(%r9), %xmm0            # rho_im1
    vmovsd 8(%r9), %xmm1            # u_im1
    vmovsd 32(%r9), %xmm2           # p_im1
    vmovsd 40(%r9), %xmm3           # gam_im1

    # Load cell i (r10)
    vmovsd 0(%r10), %xmm4           # rho_i
    vmovsd 32(%r10), %xmm6          # p_i
    vmovsd 40(%r10), %xmm7          # gam_i

    # Load cell i+1 (r11)
    vmovsd 0(%r11), %xmm8           # rho_ip1
    vmovsd 8(%r11), %xmm9           # u_ip1
    vmovsd 32(%r11), %xmm10         # p_ip1
    vmovsd 40(%r11), %xmm11         # gam_ip1

    # Condition 1: |p_ip1 - p_im1| >= min(p_im1, p_i, p_ip1)
    vmaxsd %xmm10, %xmm2, %xmm12    # max(p_ip1, p_im1)
    vminsd %xmm10, %xmm2, %xmm13    # min(p_ip1, p_im1)
    vsubsd %xmm13, %xmm12, %xmm12   # diff_p = max - min

    vminsd %xmm2, %xmm6, %xmm13     # min(p_im1, p_i)
    vminsd %xmm13, %xmm10, %xmm13   # min_p = min(min_p, p_ip1)

    vcomisd %xmm13, %xmm12          # compare diff_p >= min_p
    setae %r8b                      # r8b = 1 if true

    # Condition 2: (u_ip1 - u_im1) <= -0.2 * min(c_im1, c_i, c_ip1)
    # c_im1
    vmaxsd %xmm0, %xmm14, %xmm0     # rho_clamped_im1 = max(rho_im1, tiny)
    vmulsd %xmm2, %xmm3, %xmm3      # gam_im1 * p_im1
    vdivsd %xmm0, %xmm3, %xmm3      # (gam*p)/rho_clamped
    vsqrtsd %xmm3, %xmm3, %xmm3     # c_im1

    # c_i
    vmaxsd %xmm4, %xmm14, %xmm4     # rho_clamped_i
    vmulsd %xmm6, %xmm7, %xmm7      # gam_i * p_i
    vdivsd %xmm4, %xmm7, %xmm7      # (gam*p)/rho_clamped
    vsqrtsd %xmm7, %xmm7, %xmm7     # c_i

    # c_ip1
    vmaxsd %xmm8, %xmm14, %xmm8     # rho_clamped_ip1
    vmulsd %xmm10, %xmm11, %xmm11   # gam_ip1 * p_ip1
    vdivsd %xmm8, %xmm11, %xmm11    # (gam*p)/rho_clamped
    vsqrtsd %xmm11, %xmm11, %xmm11  # c_ip1

    # min_c
    vminsd %xmm3, %xmm7, %xmm3
    vminsd %xmm3, %xmm11, %xmm3

    # -0.2 * min_c
    vmulsd %xmm15, %xmm3, %xmm3

    # diff_u = u_ip1 - u_im1
    vmovapd %xmm9, %xmm12
    vsubsd %xmm1, %xmm12, %xmm12

    vcomisd %xmm3, %xmm12           # compare diff_u <= -0.2*min_c
    setbe %al                       # al = 1 if true

    andb %al, %r8b                  # combine conditions

    # Store shock[i] = r8b (as long)
    movzbl %r8b, %eax
    movq %rax, (%rdx)

    # Advance pointers
    addq $56, %r9
    addq $56, %r10
    addq $56, %r11
    addq $8, %rdx

    decq %rdi
    jnz .Lloop

.Lend:
    ret

.size spark_shockdetect, .-spark_shockdetect
