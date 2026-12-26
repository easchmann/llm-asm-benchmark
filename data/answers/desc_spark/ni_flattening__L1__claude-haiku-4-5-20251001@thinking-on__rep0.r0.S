.globl ni_flattening
ni_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to array of state values, doubles)
    # rdx = flat (pointer to output array, doubles)
    
    test rdi, rdi
    jle .L_exit
    
    xor rcx, rcx           # i = 0
    
.L_loop:
    cmp rcx, rdi
    jge .L_exit
    
    # Calculate base offset: 56*i (each cell occupies 56 bytes for 7 doubles)
    mov rax, rcx
    imul rax, 56
    
    # Load pressure values
    movsd xmm0, [rsi + rax + 88]    # p[i-1]: byte offset = 56*i + 88
    movsd xmm1, [rsi + rax + 144]   # p[i]: byte offset = 56*i + 144
    movsd xmm2, [rsi + rax + 200]   # p[i+1]: byte offset = 56*i + 200
    movsd xmm3, [rsi + rax + 256]   # p[i+2]: byte offset = 56*i + 256
    
    # Load velocity and pressure for i-2
    movsd xmm4, [rsi + rax + 120]   # u[i]: byte offset = 56*i + 120
    movsd xmm5, [rsi + rax + 176]   # u[i+1]: byte offset = 56*i + 176
    movsd xmm10, [rsi + rax + 32]   # p[i-2]: byte offset = 56*i + 32
    
    # Load gamma[i]
    movsd xmm6, [rsi + rax + 152]   # gamma[i]: byte offset = 56*i + 152
    
    # Compute d1 = |p[i+1] - p[i-1]|
    subsd xmm2, xmm0
    movsd xmm0, xmm2
    xorpd xmm0, xmm0              # xmm0 = 0
    subsd xmm0, xmm2              # xmm0 = -xmm2
    maxsd xmm2, xmm0              # xmm2 = max(xmm2, -xmm2) = |xmm2|
    movsd xmm7, xmm2              # xmm7 = d1
    
    # Compute d2 = |p[i+2] - p[i-2]|
    subsd xmm3, xmm10
    movsd xmm0, xmm3
    xorpd xmm0, xmm0
    subsd xmm0, xmm3
    maxsd xmm3, xmm0              # xmm3 = d2
    
    # Compute b = d1 / max(d2, 1e-99)
    movsd xmm8, [.L_min_val]
    maxsd xmm3, xmm8
    movsd xmm8, xmm7
    divsd xmm8, xmm3              # xmm8 = b
    
    # Compute z = d1 / (gamma[i] * p[i])
    movsd xmm9, xmm6
    mulsd xmm9, xmm1
    movsd xmm10, xmm7
    divsd xmm10, xmm9             # xmm10 = z
    
    # Compute a = max(0, min(1, (0.85 - b) / 0.10))
    movsd xmm11, [.L_const_085]
    subsd xmm11, xmm8
    movsd xmm0, [.L_const_010]
    divsd xmm11, xmm0
    movsd xmm0, [.L_const_1]
    minsd xmm11, xmm0
    xorpd xmm0, xmm0
    maxsd xmm11, xmm0              # xmm11 = a
    
    # Initialize f = 1
    movsd xmm13, [.L_const_1]
    
    # Check if u[i+1] < u[i]
    comisd xmm5, xmm4
    jge .L_no_update
    
    # If u[i+1] < u[i], compute f = max(a, min(1, (0.75 - z) / 0.50))
    movsd xmm14, [.L_const_075]
    subsd xmm14, xmm10
    movsd xmm0, [.L_const_050]
    divsd xmm14, xmm0
    movsd xmm0, [.L_const_1]
    minsd xmm14, xmm0
    maxsd xmm11, xmm14
    movsd xmm13, xmm11
    
.L_no_update:
    # Compute flat[i] = min(1, f)
    movsd xmm0, [.L_const_1]
    minsd xmm13, xmm0
    
    # Store result: flat[i] = xmm13
    mov rax, rcx
    imul rax, 8
    movsd [rdx + rax], xmm13
    
    inc rcx
    jmp .L_loop
    
.L_exit:
    ret

.section .rodata
.align 8
.L_min_val:
    .double 1e-99
.L_const_085:
    .double 0.85
.L_const_075:
    .double 0.75
.L_const_010:
    .double 0.10
.L_const_050:
    .double 0.50
.L_const_1:
    .double 1.0
