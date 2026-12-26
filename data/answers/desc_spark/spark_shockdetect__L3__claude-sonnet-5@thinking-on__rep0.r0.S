/* call-id: 416308 */
    .section .rodata
    .align 8
const_half:
    .double 0.5
const_negtenth:
    .double -0.1
const_absmask:
    .quad   0x7fffffffffffffff

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock

    movsd   %xmm0, %xmm15               # keep tiny
    movsd   const_half(%rip), %xmm12    # 0.5
    movsd   const_negtenth(%rip), %xmm13 # -0.1
    movsd   const_absmask(%rip), %xmm14 # abs mask (low 64 bits used)

    mov     %rdi, %rcx                  # loop counter = n
    mov     %rsi, %r8                   # r8 -> base of cell (i-1) for current i
    # rdx already points at shock[0] (first output slot)

.Lloop:
    # pressures
    movsd   32(%r8), %xmm0              # p_im1
    movsd   88(%r8), %xmm1              # p_i
    movsd   144(%r8), %xmm2             # p_ip1

    movsd   %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3                # pmin

    movsd   %xmm2, %xmm4
    subsd   %xmm0, %xmm4
    andpd   %xmm14, %xmm4               # fabs(p_ip1 - p_im1)
    mulsd   %xmm12, %xmm4               # dp = 0.5*fabs(...)

    movsd   %xmm3, %xmm5
    mulsd   %xmm12, %xmm5               # half_pmin = 0.5*pmin

    comisd  %xmm5, %xmm4                # dp vs half_pmin
    setae   %r10b                       # cond1 = dp >= half_pmin

    # velocities
    movsd   8(%r8), %xmm6                # u_im1
    movsd   120(%r8), %xmm7              # u_ip1
    subsd   %xmm6, %xmm7
    mulsd   %xmm12, %xmm7                # du = 0.5*(u_ip1 - u_im1)

    # densities clamped to tiny
    movsd   0(%r8), %xmm8
    maxsd   %xmm15, %xmm8                # den_im1
    movsd   56(%r8), %xmm9
    maxsd   %xmm15, %xmm9                # den_i
    movsd   112(%r8), %xmm10
    maxsd   %xmm15, %xmm10               # den_ip1

    # cs_im1
    movsd   40(%r8), %xmm11              # gamma_im1
    mulsd   %xmm0, %xmm11                # gamma_im1 * p_im1
    divsd   %xmm8, %xmm11                # / den_im1
    sqrtsd  %xmm11, %xmm11               # cs_im1

    # cs_i
    movsd   96(%r8), %xmm0                # gamma_i
    mulsd   %xmm1, %xmm0                  # gamma_i * p_i
    divsd   %xmm9, %xmm0                  # / den_i
    sqrtsd  %xmm0, %xmm0                  # cs_i

    # cs_ip1
    movsd   152(%r8), %xmm1               # gamma_ip1
    mulsd   %xmm2, %xmm1                  # gamma_ip1 * p_ip1
    divsd   %xmm10, %xmm1                 # / den_ip1
    sqrtsd  %xmm1, %xmm1                  # cs_ip1

    minsd   %xmm0, %xmm11
    minsd   %xmm1, %xmm11                 # csmin

    movsd   %xmm11, %xmm2
    mulsd   %xmm13, %xmm2                 # threshold = -0.1*csmin

    comisd  %xmm2, %xmm7                  # du vs threshold
    setbe   %r11b                         # cond2 = du <= threshold

    and     %r10b, %r11b                  # cond1 && cond2
    movzbl  %r11b, %eax
    mov     %rax, (%rdx)

    add     $56, %r8
    add     $8, %rdx
    dec     %rcx
    jnz     .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect
