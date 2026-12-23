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
    mov     r8, rdi            # r8 = n (loop counter)
    mov     r10, rsi           # r10 = q (base pointer)
    # rdx = shock (output pointer)
    # xmm0 = tiny

    # Load constants into xmm registers
    movsd   xmm10, const_half(%rip)    # 0.5
    movsd   xmm11, const_0_1(%rip)     # 0.1

    # Load cell -1 (base = r10)
    movsd   xmm1, 40(r10)       # p_im1 = PRES
    movsd   xmm7, 8(r10)        # velx_im1 = VELX
    movsd   xmm15, 0(r10)       # dens
    movsd   xmm4, 48(r10)       # gamma
    maxsd   xmm15, xmm0         # max(dens, tiny)
    mulsd   xmm4, xmm1          # gamma * pres
    divsd   xmm4, xmm15         # (gamma*pres)/max(dens,tiny)
    sqrtsd  xmm4, xmm4          # c_im1

    # Load cell 0 (base = r10 + 56)
    movsd   xmm2, 96(r10)       # p_i = PRES
    movsd   xmm8, 64(r10)       # velx_i = VELX
    movsd   xmm15, 56(r10)      # dens
    movsd   xmm5, 104(r10)      # gamma
    maxsd   xmm15, xmm0
    mulsd   xmm5, xmm2
    divsd   xmm5, xmm15
    sqrtsd  xmm5, xmm5          # c_i

    # Load cell 1 (base = r10 + 112)
    movsd   xmm3, 152(r10)      # p_ip1 = PRES
    movsd   xmm9, 120(r10)      # velx_ip1 = VELX
    movsd   xmm15, 112(r10)     # dens
    movsd   xmm6, 160(r10)      # gamma
    maxsd   xmm15, xmm0
    mulsd   xmm6, xmm3
    divsd   xmm6, xmm15
    sqrtsd  xmm6, xmm6          # c_ip1

    # Pointer to next cell (cell 2) = r10 + 168
    lea     r11, [r10 + 168]

    xor     r9, r9              # r9 = index i

.Loop:
    # xmm1=p_im1, xmm2=p_i, xmm3=p_ip1
    # xmm4=c_im1, xmm5=c_i, xmm6=c_ip1
    # xmm7=velx_im1, xmm8=velx_i, xmm9=velx_ip1
    # xmm10=0.5, xmm11=0.1

    # minp = min(p_im1, p_i, p_ip1)
    movapd  xmm12, xmm1
    minsd   xmm12, xmm2
    minsd   xmm12, xmm3         # xmm12 = minp

    # minc = min(c_im1, c_i, c_ip1)
    movapd  xmm13, xmm4
    minsd   xmm13, xmm5
    minsd   xmm13, xmm6         # xmm13 = minc

    # divv = 0.5 * (velx_ip1 - velx_im1)
    movapd  xmm14, xmm9
    subsd   xmm14, xmm7
    mulsd   xmm14, xmm10        # xmm14 = divv

    # gradp = 0.5 * |p_ip1 - p_im1|
    movapd  xmm15, xmm3
    subsd   xmm15, xmm1
    mulsd   xmm15, xmm10
    andpd   xmm15, const_abs_mask(%rip)  # xmm15 = |gradp|

    # Condition 1: gradp >= 0.5 * minp
    mulsd   xmm12, xmm10        # xmm12 = 0.5 * minp
    ucomisd xmm15, xmm12
    setae   al                  # al = (gradp >= 0.5*minp)

    # Condition 2: -0.1 * minc >= divv
    movsd   xmm12, const_m0_1(%rip)  # -0.1
    mulsd   xmm12, xmm13        # xmm12 = -0.1 * minc
    ucomisd xmm12, xmm14
    setae   bl                  # bl = (-0.1*minc >= divv)

    # Combine conditions
    andb    al, bl
    movzx   rax, al
    mov     [rdx + r9*8], rax   # shock[i] = al

    # Shift registers for next iteration
    movapd  xmm1, xmm2          # p_im1 = p_i
    movapd  xmm2, xmm3          # p_i = p_ip1
    movapd  xmm4, xmm5          # c_im1 = c_i
    movapd  xmm5, xmm6          # c_i = c_ip1
    movapd  xmm7, xmm8          # velx_im1 = velx_i
    movapd  xmm8, xmm9          # velx_i = velx_ip1

    inc     r9                  # i++
    dec     r8                  # remaining--
    jz      .Done

    # Load next cell (i+2) into p_ip1, c_ip1, velx_ip1
    movsd   xmm3, 40(r11)       # p_ip1 = PRES
    movsd   xmm9, 8(r11)        # velx_ip1 = VELX
    movsd   xmm12, 0(r11)       # dens
    movsd   xmm13, 48(r11)      # gamma
    maxsd   xmm12, xmm0         # max(dens, tiny)
    mulsd   xmm13, xmm3         # gamma * pres
    divsd   xmm13, xmm12        # (gamma*pres)/max(dens,tiny)
    sqrtsd  xmm13, xmm13        # sound speed
    movapd  xmm6, xmm13         # c_ip1

    add     r11, 56             # advance to next cell
    jmp     .Loop

.Done:
    ret
.size spark_shockdetect, .-spark_shockdetect
