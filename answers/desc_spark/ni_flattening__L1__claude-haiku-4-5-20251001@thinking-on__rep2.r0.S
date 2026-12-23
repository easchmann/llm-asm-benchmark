.globl ni_flattening
ni_flattening:
    # rdi = n
    # rsi = q (pointer to doubles)
    # rdx = flat (pointer to doubles, output)
    
    test rdi, rdi
    jle .L_end
    
    xor rcx, rcx  # i = 0
.L_loop:
    cmp rcx, rdi
    jge .L_end
    
    # Compute 7*i for indexing into q array
    mov r8, rcx
    imul r8, 7
    
    # Load p[i-2] at q[7*i + 4] and p[i+2] at q[7*i + 32]
    movsd xmm0, [rsi + r8*8 + 32]    # p[i-2]
    movsd xmm1, [rsi + r8*8 + 256]   # p[i+2]
    
    # d2 = |p[i+2] - p[i-2]|
    subsd xmm1, xmm0
    andpd xmm1, [rip + .abs_mask]
    
    # Load p[i-1] at q[7*i + 11] and p[i+1] at q[7*i + 25]
    movsd xmm0, [rsi + r8*8 + 88]    # p[i-1]
    movsd xmm2, [rsi + r8*8 + 200]   # p[i+1]
    
    # d1 = |p[i+1] - p[i-1]|
    subsd xmm2, xmm0
    andpd xmm2, [rip + .abs_mask]
    
    # b = d1 / max(d2, 1e-99)
    movsd xmm3, [rip + .min_threshold]
    maxsd xmm3, xmm1
    movsd xmm4, xmm2
    divsd xmm4, xmm3
    
    # Load p[i] at q[7*i + 18] and gamma[i] at q[7*i + 19]
    movsd xmm0, [rsi + r8*8 + 144]   # p[i]
    movsd xmm5, [rsi + r8*8 + 152]   # gamma[i]
    
    # z = d1 / (gamma[i] * p[i])
    mulsd xmm5, xmm0
    movsd xmm6, xmm2
    divsd xmm6, xmm5
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd xmm7, [rip + .const_085]
    subsd xmm7, xmm4
    divsd xmm7, [rip + .const_010]
    minsd xmm7, [rip + .const_1]
    maxsd xmm7, [rip + .const_0]
    
    # f = 1.0
    movsd xmm8, [rip + .const_1]
    
    # Load u[i] at q[7*i + 15] and u[i+1] at q[7*i + 22]
    movsd xmm9, [rsi + r8*8 + 120]   # u[i]
    movsd xmm10, [rsi + r8*8 + 176]  # u[i+1]
    
    # if u[i+1] < u[i]: compute f = max(a, min(1, (0.75 - z) / 0.50))
    comisd xmm10, xmm9
    jae .L_skip_update
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd xmm11, [rip + .const_075]
    subsd xmm11, xmm6
    divsd xmm11, [rip + .const_050]
    minsd xmm11, [rip + .const_1]
    maxsd xmm11, xmm7
    movsd xmm8, xmm11
    
.L_skip_update:
    # flat[i] = min(1, f)
    minsd xmm8, [rip + .const_1]
    movsd [rdx + rcx*8], xmm8
    
    inc rcx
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
