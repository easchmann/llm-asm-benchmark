.globl heat3d
.type heat3d, @function

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    
    # Load constants into preserved XMM registers
    movsd c_quarter(%rip), %xmm14   # 0.25
    movsd c_eighth(%rip), %xmm15    # 0.125
    
    # Precompute n*n for stride in i-direction
    mov %rsi, %r8
    imul %rsi, %r8
    
    # Main timestep loop
    xor %r9, %r9                # r9 = tstep counter
    
loop_tsteps:
    cmp %rdi, %r9
    jge end_tsteps
    
    # Pass 1: Compute B from A
    mov $1, %r10               # r10 = i
    
loop_pass1_i:
    lea -1(%rsi), %rax         # rax = n - 1
    cmp %rax, %r10
    jge end_pass1_i
    
    mov $1, %r11               # r11 = j
    
loop_pass1_j:
    lea -1(%rsi), %rax
    cmp %rax, %r11
    jge end_pass1_j
    
    mov $1, %r12               # r12 = k
    
loop_pass1_k:
    lea -1(%rsi), %rax
    cmp %rax, %r12
    jge end_pass1_k
    
    # Compute linear index: idx = (i*n + j)*n + k
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rsi, %rax
    add %r12, %rax
    
    # Load center and neighbor values from A
    movsd (%rdx,%rax,8), %xmm0    # A[i,j,k]
    
    mov %rax, %r13
    add %r8, %r13
    movsd (%rdx,%r13,8), %xmm1    # A[i+1,j,k]
    
    mov %rax, %r13
    sub %r8, %r13
    movsd (%rdx,%r13,8), %xmm2    # A[i-1,j,k]
    
    mov %rax, %r13
    add %rsi, %r13
    movsd (%rdx,%r13,8), %xmm3    # A[i,j+1,k]
    
    mov %rax, %r13
    sub %rsi, %r13
    movsd (%rdx,%r13,8), %xmm4    # A[i,j-1,k]
    
    lea 1(%rax), %r13
    movsd (%rdx,%r13,8), %xmm5    # A[i,j,k+1]
    
    lea -1(%rax), %r13
    movsd (%rdx,%r13,8), %xmm6    # A[i,j,k-1]
    
    # Compute B[i,j,k] = 0.25*A[i,j,k] + 0.125*sum(neighbors)
    movsd %xmm0, %xmm7
    mulsd %xmm14, %xmm7
    
    movsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    
    # Store result in B
    movsd %xmm7, (%rcx,%rax,8)
    
    inc %r12
    jmp loop_pass1_k
    
end_pass1_k:
    inc %r11
    jmp loop_pass1_j
    
end_pass1_j:
    inc %r10
    jmp loop_pass1_i
    
end_pass1_i:
    
    # Pass 2: Compute A from B
    mov $1, %r10
    
loop_pass2_i:
    lea -1(%rsi), %rax
    cmp %rax, %r10
    jge end_pass2_i
    
    mov $1, %r11
    
loop_pass2_j:
    lea -1(%rsi), %rax
    cmp %rax, %r11
    jge end_pass2_j
    
    mov $1, %r12
    
loop_pass2_k:
    lea -1(%rsi), %rax
    cmp %rax, %r12
    jge end_pass2_k
    
    # Compute linear index
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rsi, %rax
    add %r12, %rax
    
    # Load values from B
    movsd (%rcx,%rax,8), %xmm0
    
    mov %rax, %r13
    add %r8, %r13
    movsd (%rcx,%r13,8), %xmm1
    
    mov %rax, %r13
    sub %r8, %r13
    movsd (%rcx,%r13,8), %xmm2
    
    mov %rax, %r13
    add %rsi, %r13
    movsd (%rcx,%r13,8), %xmm3
    
    mov %rax, %r13
    sub %rsi, %r13
    movsd (%rcx,%r13,8), %xmm4
    
    lea 1(%rax), %r13
    movsd (%rcx,%r13,8), %xmm5
    
    lea -1(%rax), %r13
    movsd (%rcx,%r13,8), %xmm6
    
    # Compute result with same formula
    movsd %xmm0, %xmm7
    mulsd %xmm14, %xmm7
    
    movsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    
    # Store in A
    movsd %xmm7, (%rdx,%rax,8)
    
    inc %r12
    jmp loop_pass2_k
    
end_pass2_k:
    inc %r11
    jmp loop_pass2_j
    
end_pass2_j:
    inc %r10
    jmp loop_pass2_i
    
end_pass2_i:
    
    inc %r9
    jmp loop_tsteps
    
end_tsteps:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    leave
    ret

.section .rodata
.align 8
c_quarter: .double 0.25
c_eighth: .double 0.125
