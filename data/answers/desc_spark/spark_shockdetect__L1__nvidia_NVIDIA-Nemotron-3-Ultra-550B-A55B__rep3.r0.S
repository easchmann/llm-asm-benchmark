.section .rodata
.align 16
half:       .double 0.5
tenth:      .double 0.1
neg_tenth:  .double -0.1
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   xmm0 = tiny
    #   rdx = shock

    # Save tiny to xmm1
    vmovapd %xmm0, %xmm1

    # Load constants
    vmovsd half(%rip), %xmm2
    vmovsd tenth(%rip), %xmm3
    vmovsd neg_tenth(%rip), %xmm4

    # Load cell -1 (base = q)
    vmovsd (%rsi), %xmm14           # rho
    vmaxsd %xmm1, %xmm14, %xmm14    # max(rho, tiny)
    vmovsd 40(%rsi), %xmm15         # gamma
    vmulsd 32(%rsi), %xmm15, %xmm15 # gamma * p
    vdivsd %xmm14, %xmm15, %xmm15   # (gamma*p)/max
    vsqrtsd %xmm15, %xmm15, %xmm5   # c_im1
    vmovsd 32(%rsi), %xmm8          # p_im1
    vmovsd 8(%rsi), %xmm11          # u_im1

    # Load cell 0 (base = q + 56)
    vmovsd 56(%rsi), %xmm14         # rho
    vmaxsd %xmm1, %xmm14, %xmm14
    vmovsd 96(%rsi), %xmm15         # gamma
    vmulsd 88(%rsi), %xmm15, %xmm15
    vdivsd %xmm14, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm6   # c_i
    vmovsd 88(%rsi), %xmm9          # p_i
    vmovsd 64(%rsi), %xmm12         # u_i

    # Set next_ptr to cell 1 (q + 112)
    lea 112(%rsi), %r8

    # Loop counter
    xor %rcx, %rcx

.Lloop:
    # Load cell i+1 from %r8
    vmovsd (%r8), %xmm14            # rho
    vmaxsd %xmm1, %xmm14, %xmm14
    vmovsd 40(%r8), %xmm15          # gamma
    vmulsd 32(%r8), %xmm15, %xmm15
    vdivsd %xmm14, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm7   # c_ip1
    vmovsd 32(%r8), %xmm10          # p_ip1
    vmovsd 8(%r8), %xmm13           # u_ip1

    # pmin = min(p_im1, p_i, p_ip1)
    vmovapd %xmm8, %xmm14
    vminsd %xmm9, %xmm14, %xmm14
    vminsd %xmm10, %xmm14, %xmm14

    # cmin = min(c_im1, c_i, c_ip1)
    vmovapd %xmm5, %xmm15
    vminsd %xmm6, %xmm15, %xmm15
    vminsd %xmm7, %xmm15, %xmm15

    # half_pmin = 0.5 * pmin
    vmulsd %xmm2, %xmm14, %xmm14

    # grad = |0.5 * (p_ip1 - p_im1)|
    vsubsd %xmm8, %xmm10, %xmm0     # p_ip1 - p_im1
    vmulsd %xmm2, %xmm0, %xmm0      # *0.5
    vandpd abs_mask(%rip), %xmm0, %xmm0  # absolute value

    # condition1: grad >= half_pmin  -> half_pmin <= grad
    vcmplesd %xmm0, %xmm14, %xmm14  # xmm14 = mask1

    # div = 0.5 * (u_ip1 - u_im1)
    vsubsd %xmm11, %xmm13, %xmm0    # u_ip1 - u_im1
    vmulsd %xmm2, %xmm0, %xmm0      # div

    # neg_0_1_cmin = -0.1 * cmin
    vmulsd %xmm4, %xmm15, %xmm15    # xmm15 = -0.1 * cmin

    # condition2: div <= neg_0_1_cmin
    vcmplesd %xmm15, %xmm0, %xmm15  # xmm15 = mask2

    # combine masks
    vandpd %xmm15, %xmm14, %xmm14

    # convert to integer 1/0
    vmovmskpd %xmm14, %eax
    movq %rax, (%rdx, %rcx, 8)      # shock[i] = eax (0 or 1)

    # Shift registers for next iteration
    vmovapd %xmm6, %xmm5   # c_im1 = c_i
    vmovapd %xmm7, %xmm6   # c_i = c_ip1
    vmovapd %xmm9, %xmm8   # p_im1 = p_i
    vmovapd %xmm10, %xmm9  # p_i = p_ip1
    vmovapd %xmm12, %xmm11 # u_im1 = u_i
    vmovapd %xmm13, %xmm12 # u_i = u_ip1

    # Increment next_ptr by 56 bytes (7 doubles)
    addq $56, %r8

    # Increment loop counter
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lloop

    ret
.size spark_shockdetect, .-spark_shockdetect
