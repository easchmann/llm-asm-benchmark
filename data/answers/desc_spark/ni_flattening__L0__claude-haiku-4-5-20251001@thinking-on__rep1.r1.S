.globl ni_flattening
.section .rodata
.align 8
.lc_threshold: .double 1e-99
.lc_085: .double 0.85
.lc_010: .double 0.10
.lc_100: .double 1.0
.lc_000: .double 0.0
.lc_075: .double 0.75
.lc_050: .double 0.50

ni_flattening:
    test %rdi, %rdi
    jle .end
    
    xor %r8, %r8            # i = 0
    
.loop:
    cmp %r8, %rdi
    jle .end
    
    # rcx = 7 * (i + 2) * 8 = 56*i + 112
    mov %r8, %rcx
    imul $56, %rcx
    add $112, %rcx
    
    # Compute dp = |Q(i+1, PRES) - Q(i-1, PRES)|
    # Q(i+1, PRES) is at offset 56 + 32 = 88 from base
    # Q(i-1, PRES) is at offset -56 + 32 = -24 from base  (or offset 56*i + 112 - 56 + 32)
    movsd 56(%rsi, %rcx), %xmm0          # Q(i+1, PRES)
    movsd -56(%rsi, %rcx), %xmm1         # Q(i-1, PRES)
    subsd %xmm1, %xmm0
    # Take absolute value
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1                   # xmm1 = |dp|
    
    # Compute dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
    movsd 112(%rsi, %rcx), %xmm0         # Q(i+2, PRES)
    movsd -112(%rsi, %rcx), %xmm2        # Q(i-2, PRES)
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    maxsd %xmm3, %xmm2                   # xmm2 = |dp2|
    
    # b = dp / max(dp2, 1e-99)
    movsd .lc_threshold(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0                   # xmm0 = b
    
    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    movsd (%rsi, %rcx), %xmm3            # Q(i, GAMC) at offset 5*8 = 40
    movsd -8(%rsi, %rcx), %xmm4          # Q(i, PRES) at offset 4*8 = 32
    mulsd %xmm4, %xmm3
    movsd %xmm1, %xmm2
    divsd %xmm3, %xmm2                   # xmm2 = z
    
    # a = (0.85 - b) / 0.10
    movsd .lc_085(%rip), %xmm3
    subsd %xmm0, %xmm3
    movsd .lc_010(%rip), %xmm4
    divsd %xmm4, %xmm3                   # xmm3 = a
    
    # Clamp a to [0, 1]
    movsd .lc_000(%rip), %xmm4
    maxsd %xmm4, %xmm3
    movsd .lc_100(%rip), %xmm4
    minsd %xmm4, %xmm3                   # xmm3 = a clamped
    
    # f = 1.0
    movsd .lc_100(%rip), %xmm0
    
    # Check if Q(i+1, VELX) < Q(i, VELX)
    movsd 64(%rsi, %rcx), %xmm4          # Q(i+1, VELX) at offset 56 + 8 = 64
    movsd 8(%rsi, %rcx), %xmm5           # Q(i, VELX) at offset 8
    comisd %xmm5, %xmm4
    jae .skip_fz
    
    # fz = (0.75 - z) / 0.50
    movsd .lc_075(%rip), %xmm4
    subsd %xmm2, %xmm4
    movsd .lc_050(%rip), %xmm5
    divsd %xmm5, %xmm4                   # xmm4 = fz
    
    # Clamp fz to [0, 1]
    movsd .lc_000(%rip), %xmm5
    maxsd %xmm5, %xmm4
    movsd .lc_100(%rip), %xmm5
    minsd %xmm5, %xmm4
    
    # f = max(a, fz)
    maxsd %xmm4, %xmm3
    movsd %xmm3, %xmm0
    
.skip_fz:
    # flat[i] = min(f, 1.0)
    movsd .lc_100(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8
    jmp .loop
    
.end:
    ret
