.globl ni_flattening
ni_flattening:
    testq %rdi, %rdi
    jle .L_end
    
    xorq %rcx, %rcx
.L_loop:
    cmpq %rcx, %rdi
    jge .L_end
    
    movq %rcx, %r8
    imulq $7, %r8
    
    # Load p[i-2] and p[i+2]
    movsd 32(%rsi,%r8,8), %xmm0
    movsd 256(%rsi,%r8,8), %xmm1
    
    # d2 = |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm1
    andpd .abs_mask(%rip), %xmm1
    
    # Load p[i-1] and p[i+1]
    movsd 88(%rsi,%r8,8), %xmm0
    movsd 200(%rsi,%r8,8), %xmm2
    
    # d1 = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm2
    andpd .abs_mask(%rip), %xmm2
    
    # b = d1 / max(d2, 1e-99)
    movsd .min_threshold(%rip), %xmm3
    maxsd %xmm1, %xmm3
    movsd %xmm2, %xmm4
    divsd %xmm3, %xmm4
    
    # Load p[i] and gamma[i]
    movsd 144(%rsi,%r8,8), %xmm0
    movsd 152(%rsi,%r8,8), %xmm5
    
    # z = d1 / (gamma[i] * p[i])
    mulsd %xmm0, %xmm5
    movsd %xmm2, %xmm6
    divsd %xmm5, %xmm6
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .const_085(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd .const_010(%rip), %xmm7
    minsd .const_1(%rip), %xmm7
    maxsd .const_0(%rip), %xmm7
    
    # f = 1.0
    movsd .const_1(%rip), %xmm8
    
    # Load u[i] and u[i+1]
    movsd 120(%rsi,%r8,8), %xmm9
    movsd 176(%rsi,%r8,8), %xmm10
    
    # if u[i+1] < u[i]: compute f
    comisd %xmm9, %xmm10
    jae .L_skip_update
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd .const_075(%rip), %xmm11
    subsd %xmm6, %xmm11
    divsd .const_050(%rip), %xmm11
    minsd .const_1(%rip), %xmm11
    maxsd %xmm7, %xmm11
    movsd %xmm11, %xmm8
    
.L_skip_update:
    # flat[i] = min(1, f)
    minsd .const_1(%rip), %xmm8
    movsd %xmm8, (%rdx,%rcx,8)
    
    incq %rcx
    jmp .L_loop
    
.L_end:
    ret

.section .rodata
.align 16
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.const_0:
    .double 0.0
.const_1:
    .double 1.0
.min_threshold:
    .double 1e-99
.const_085:
    .double 0.85
.const_010:
    .double 0.10
.const_075:
    .double 0.75
.const_050:
    .double 0.50
