.section .rodata
.align 16
const_half:     .double 0.5
const_0_1:      .double 0.1
const_m0_1:     .double -0.1
const_abs_mask: .quad 0x7fffffffffffffff
                .quad 0

.section .text
.code64
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    mov     %rdi, %r8            # r8 = n (loop counter)
    mov     %rsi, %r10           # r10 = q (base pointer)
    # rdx = shock (output pointer)
    # xmm0 = tiny

    # Load constants into xmm registers
    movsd   const_half(%rip), %xmm10    # 0.5
    movsd   const_0_1(%rip), %xmm11     # 0.1

    # Load cell -1 (base = r10)
    movsd   40(%r10), %xmm1       # p_im1 = PRES
    movsd   8(%r10), %xmm7        # velx_im1 = VELX
    movsd   0(%r10), %xmm12       # dens
    movsd   48(%r10), %xmm4       # gamma
    maxsd   %xmm0, %xmm12         # max(dens, tiny)
    mulsd   %xmm1, %xmm4          # gamma * pres
    divsd   %xmm12, %xmm4         # (gamma*pres)/max(dens,tiny)
    sqrtsd  %xmm4, %xmm4          # c_im1

    # Load cell 0 (base = r10 + 56)
    movsd   96(%r10), %xmm2       # p_i = PRES
    movsd   64(%r10), %xmm8       # velx_i = VELX
    movsd   56(%r10), %xmm12      # dens
    movsd   104(%r10), %xmm5      # gamma
    maxsd   %xmm0, %xmm12
    mulsd   %xmm2, %xmm5
    divsd   %xmm12, %xmm5
    sqrtsd  %xmm5, %xmm5          # c_i

    # Load cell 1 (base = r10 + 112)
    movsd   152(%r10), %xmm3      # p_ip1 = PRES
    movsd   120(%r10), %xmm9      # velx_ip1 = VELX
    movsd   112(%r10), %xmm12     # dens
    movsd   160(%r10), %xmm6      # gamma
    maxsd   %xmm0, %xmm12
    mulsd   %xmm3, %xmm6
    divsd   %xmm12, %xmm6
    sqrtsd  %xmm6, %xmm6          # c_ip1

    # Pointer to next cell (cell 2) = r10 + 168
    lea     168(%r10), %r11

    xor     %r9, %r9              # r9 = index i

.Loop:
    # xmm1=p_im1, xmm2=p_i, xmm3=p_ip1
    # xmm4=c_im1, xmm5=c_i, xmm6=c_ip1
    # xmm7=velx_im1, xmm8=velx_i, xmm9=velx_ip1
    # xmm10=0.5, xmm11=0.1

    # minp = min(p_im1, p_i, p_ip1)
    movapd  %xmm1, %xmm12
    minsd   %xmm2, %xmm12
    minsd   %xmm3, %xmm12         # xmm12 = minp

    # minc = min(c_im1, c_i, c_ip1)
    movapd  %xmm4, %xmm13
    minsd   %xmm5, %xmm13
    minsd   %xmm6, %xmm13         # xmm13 = minc

    # divv = 0.5 * (velx_ip1 - velx_im1)
    movapd  %xmm9, %xmm14
    subsd   %xmm7, %xmm14
    mulsd   %xmm10, %xmm14        # xmm14 = divv

    # gradp = 0.5 * |p_ip1 - p_im1|
    movapd  %xmm3, %xmm15
    subsd   %xmm1, %xmm15
    mulsd   %xmm10, %xmm15
    andpd   const_abs_mask(%rip), %xmm15  # xmm15 = |gradp|

    # Condition 1: gradp >= 0.5 * minp
    mulsd   %xmm10, %xmm12        # xmm12 = 0.5 * minp
    ucomisd %xmm12, %xmm15
    setae   %al                   # al = (gradp >= 0.5*minp)

    # Condition 2: -0.1 * minc >= divv
    movsd   const_m0_1(%rip), %xmm12  # -0.1
    mulsd   %xmm13, %xmm12        # xmm12 = -0.1 * minc
    ucomisd %xmm14, %xmm12
    setae   %cl                   # cl = (-0.1*minc >= divv)

    # Combine conditions
    andb    %cl, %al
    movzbl  %al, %eax
    mov     %rax, (%rdx,%r9,8)    # shock[i] = al

    # Shift registers for next iteration
    movapd  %xmm2, %xmm1          # p_im1 = p_i
    movapd  %xmm3, %xmm2          # p_i = p_ip1
    movapd  %xmm5, %xmm4          # c_im1 = c_i
    movapd  %xmm6, %xmm5          # c_i = c_ip1
    movapd  %xmm8, %xmm7          # velx_im1 = velx_i
    movapd  %xmm9, %xmm8          # velx_i = velx_ip1

    inc     %r9                   # i++
    dec     %r8                   # remaining--
    jz      .Done

    # Load next cell (i+2) into p_ip1, c_ip1, velx_ip1
    movsd   40(%r11), %xmm3       # p_ip1 = PRES
    movsd   8(%r11), %xmm9        # velx_ip1 = VELX
    movsd   0(%r11), %xmm12       # dens
    movsd   48(%r11), %xmm13      # gamma
    maxsd   %xmm0, %xmm12         # max(dens, tiny)
    mulsd   %xmm3, %xmm13         # gamma * pres
    divsd   %xmm12, %xmm13        # (gamma*pres)/max(dens,tiny)
    sqrtsd  %xmm13, %xmm13        # sound speed
    movapd  %xmm13, %xmm6         # c_ip1

    add     $56, %r11             # advance to next cell
    jmp     .Loop

.Done:
    ret
.size spark_shockdetect, .-spark_shockdetect
