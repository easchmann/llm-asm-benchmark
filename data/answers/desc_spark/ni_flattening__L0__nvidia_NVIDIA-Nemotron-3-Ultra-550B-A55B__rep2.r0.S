.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c_1e_99:
    .double 1e-99
c_0_85:
    .double 0.85
c_0_10:
    .double 0.10
c_0_75:
    .double 0.75
c_0_50:
    .double 0.50
c_1_0:
    .double 1.0
c_0_0:
    .double 0.0

.section .text
.global ni_flattening
.type ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Save callee-saved registers if needed (none used)

    # Load constants into XMM registers
    movapd  %xmm7, abs_mask(%rip)      # absolute value mask
    movsd   %xmm8, c_1e_99(%rip)       # 1e-99
    movsd   %xmm9, c_0_85(%rip)        # 0.85
    movsd   %xmm10, c_0_10(%rip)       # 0.10
    movsd   %xmm11, c_0_75(%rip)       # 0.75
    movsd   %xmm12, c_0_50(%rip)       # 0.50
    movsd   %xmm13, c_1_0(%rip)        # 1.0
    movsd   %xmm14, c_0_0(%rip)        # 0.0

    xor     %rcx, %rcx                 # i = 0
    mov     $112, %r8                  # base = 56*i + 112 (for i=0)

.Lloop:
    cmp     %rcx, %rdi
    jge     .Lend

    # Load pressures (PRES = 4)
    movsd   %xmm0, (%rsi,%r8,1,32)     # PRES_i   = q[base + 32]
    movsd   %xmm1, 88(%rsi,%r8)        # PRES_i1  = q[base + 88]
    movsd   %xmm2, -24(%rsi,%r8)       # PRES_im1 = q[base - 24]
    movsd   %xmm3, 144(%rsi,%r8)       # PRES_i2  = q[base + 144]
    movsd   %xmm4, -80(%rsi,%r8)       # PRES_im2 = q[base - 80]

    # dp = PRES_i1 - PRES_im1
    movsd   %xmm5, %xmm1
    subsd   %xmm5, %xmm2
    # dp2 = PRES_i2 - PRES_im2
    movsd   %xmm6, %xmm3
    subsd   %xmm6, %xmm4

    # Absolute values
    andpd   %xmm5, %xmm7
    andpd   %xmm6, %xmm7

    # b = dp / max(dp2, 1e-99)
    maxsd   %xmm6, %xmm8               # xmm6 = max(dp2, 1e-99)
    movsd   %xmm15, %xmm5              # save dp for z
    divsd   %xmm5, %xmm6               # xmm5 = b

    # a = (0.85 - b) / 0.10
    movsd   %xmm6, %xmm9               # 0.85
    subsd   %xmm6, %xmm5               # 0.85 - b
    divsd   %xmm6, %xmm10              # /0.10
    # a = clamp(a, 0.0, 1.0)
    maxsd   %xmm6, %xmm14
    minsd   %xmm6, %xmm13              # a in xmm6

    # z = dp / (GAMC_i * PRES_i)   (GAMC = 5)
    movsd   %xmm5, 40(%rsi,%r8)        # GAMC_i
    mulsd   %xmm5, %xmm0               # GAMC_i * PRES_i
    divsd   %xmm15, %xmm5              # z = dp / (GAMC_i * PRES_i)  (dp in xmm15)

    # f = 1.0
    movsd   %xmm5, %xmm13              # f = 1.0

    # if (VELX_i1 < VELX_i)   (VELX = 1)
    movsd   %xmm0, 64(%rsi,%r8)        # VELX_i1
    movsd   %xmm1, 8(%rsi,%r8)         # VELX_i
    ucomisd %xmm0, %xmm1
    jae     .Lskip_if                  # jump if VELX_i1 >= VELX_i

    # fz = (0.75 - z) / 0.50
    movsd   %xmm2, %xmm11              # 0.75
    subsd   %xmm2, %xmm15              # 0.75 - z
    divsd   %xmm2, %xmm12              # /0.50
    # fz = min(fz, 1.0)
    minsd   %xmm2, %xmm13
    # f = max(a, fz)
    maxsd   %xmm6, %xmm2               # a in xmm6, fz in xmm2 -> result in xmm6
    movsd   %xmm5, %xmm6               # f = max(a, fz)

.Lskip_if:
    # flat[i] = min(f, 1.0)
    minsd   %xmm5, %xmm13
    movsd   (%rdx,%rcx,8), %xmm5

    # Next iteration
    add     $1, %rcx
    add     $56, %r8
    jmp     .Lloop

.Lend:
    ret
