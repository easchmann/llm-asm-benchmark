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
    xor %r8d, %r8d          # i = 0
    test %rdi, %rdi
    jle .end
    
.loop:
    cmp %r8, %rdi
    jle .end
    
    mov %r8, %rcx
    imul $56, %rcx          # rcx = i * 56
    
    # Compute dp = |Q(i+1, PRES) - Q(i-1, PRES)|
    movsd 200(%rsi, %rcx), %xmm0
    movsd 88(%rsi, %rcx), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0             # xmm0 = |dp|
    
    # Compute dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
    movsd 256(%rsi, %rcx), %xmm2
    movsd 32(%rsi, %rcx), %xmm3
    subsd %xmm3, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm2             # xmm2 = |dp2|
    
    # b = dp / max(dp2, 1e-99)
    movsd .lc_threshold(%rip), %xmm4
    maxsd %xmm4, %xmm2
    movapd %xmm0, %xmm5
    divsd %xmm2, %xmm5             # xmm5 = b
    
    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    movsd 152(%rsi, %rcx), %xmm4
    movsd 144(%rsi, %rcx), %xmm3
    mulsd %xmm3, %xmm4
    movapd %xmm0, %xmm6
    divsd %xmm4, %xmm6             # xmm6 = z
    
    # a = (0.85 - b) / 0.10
    movsd .lc_085(%rip), %xmm1
    subsd %xmm5, %xmm1
    movsd .lc_010(%rip), %xmm2
    divsd %xmm2, %xmm1             # xmm1 = a
    
    # Clamp a to [0, 1]
    movsd .lc_100(%rip), %xmm2
    minsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    
    # f = 1.0
    movsd .lc_100(%rip), %xmm4
    
    # Check if Q(i+1, VELX) < Q(i, VELX)
    movsd 176(%rsi, %rcx), %xmm2
    movsd 120(%rsi, %rcx), %xmm3
    comisd %xmm3, %xmm2
    jae .skip_fz
    
    # fz = (0.75 - z) / 0.50
    movsd .lc_075(%rip), %xmm5
    subsd %xmm6, %xmm5
    movsd .lc_050(%rip), %xmm7
    divsd %xmm7, %xmm5             # xmm5 = fz
    
    # Clamp fz to [0, 1]
    movsd .lc_100(%rip), %xmm2
    minsd %xmm2, %xmm5
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm5
    
    # f = max(a, fz)
    maxsd %xmm5, %xmm1
    movapd %xmm1, %xmm4
    
.skip_fz:
    # flat[i] = min(f, 1.0)
    movsd .lc_100(%rip), %xmm2
    minsd %xmm2, %xmm4
    movsd %xmm4, (%rdx, %r8, 8)
    
    inc %r8
    jmp .loop
    
.end:
    ret
