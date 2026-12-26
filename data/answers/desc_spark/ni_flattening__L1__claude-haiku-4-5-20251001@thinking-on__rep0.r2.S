.globl ni_flattening
ni_flattening:
    # Arguments:
    # %rdi = n (number of cells)
    # %rsi = q (pointer to array of state values, doubles)
    # %rdx = flat (pointer to output array, doubles)
    
    testq %rdi, %rdi
    jle .L_exit
    
    xorq %rcx, %rcx           # i = 0
    
.L_loop:
    cmpq %rdi, %rcx
    jge .L_exit
    
    # Calculate base offset: 56*i (each cell occupies 56 bytes for 7 doubles)
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load pressure values
    movsd 88(%rsi, %rax), %xmm0     # p[i-1]
    movsd 144(%rsi, %rax), %xmm1    # p[i]
    movsd 200(%rsi, %rax), %xmm2    # p[i+1]
    movsd 256(%rsi, %rax), %xmm3    # p[i+2]
    
    # Load velocity and pressure for i-2
    movsd 120(%rsi, %rax), %xmm4    # u[i]
    movsd 176(%rsi, %rax), %xmm5    # u[i+1]
    movsd 32(%rsi, %rax), %xmm10    # p[i-2]
    
    # Load gamma[i]
    movsd 152(%rsi, %rax), %xmm6    # gamma[i]
    
    # Compute d1 = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm2              # xmm2 = p[i+1] - p[i-1]
    xorpd %xmm0, %xmm0              # xmm0 = 0
    subsd %xmm2, %xmm0              # xmm0 = 0 - xmm2
    maxsd %xmm0, %xmm2              # xmm2 = max(xmm2, xmm0) = |p[i+1] - p[i-1]|
    movsd %xmm2, %xmm7              # xmm7 = d1
    
    # Compute d2 = |p[i+2] - p[i-2]|
    subsd %xmm10, %xmm3             # xmm3 = p[i+2] - p[i-2]
    xorpd %xmm10, %xmm10            # xmm10 = 0
    subsd %xmm3, %xmm10             # xmm10 = 0 - xmm3
    maxsd %xmm10, %xmm3             # xmm3 = max(xmm3, xmm10) = |p[i+2] - p[i-2]|
    
    # Compute b = d1 / max(d2, 1e-99)
    movsd .L_min_val(%rip), %xmm8
    maxsd %xmm8, %xmm3
    movsd %xmm7, %xmm8
    divsd %xmm3, %xmm8              # xmm8 = b
    
    # Compute z = d1 / (gamma[i] * p[i])
    movsd %xmm6, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm7, %xmm10
    divsd %xmm9, %xmm10             # xmm10 = z
    
    # Compute a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .L_const_085(%rip), %xmm11
    subsd %xmm8, %xmm11
    movsd .L_const_010(%rip), %xmm0
    divsd %xmm0, %xmm11
    movsd .L_const_1(%rip), %xmm0
    minsd %xmm0, %xmm11
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm11             # xmm11 = a
    
    # Initialize f = 1
    movsd .L_const_1(%rip), %xmm13
    
    # Check if u[i+1] < u[i]
    comisd %xmm4, %xmm5
    jae .L_no_update
    
    # If u[i+1] < u[i], compute f = max(a, min(1, (0.75 - z) / 0.50))
    movsd .L_const_075(%rip), %xmm14
    subsd %xmm10, %xmm14
    movsd .L_const_050(%rip), %xmm0
    divsd %xmm0, %xmm14
    movsd .L_const_1(%rip), %xmm0
    minsd %xmm0, %xmm14
    maxsd %xmm14, %xmm11
    movsd %xmm11, %xmm13
    
.L_no_update:
    # Compute flat[i] = min(1, f)
    movsd .L_const_1(%rip), %xmm0
    minsd %xmm0, %xmm13
    
    # Store result: flat[i] = xmm13
    movq %rcx, %rax
    imulq $8, %rax
    movsd %xmm13, (%rdx, %rax)
    
    incq %rcx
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
