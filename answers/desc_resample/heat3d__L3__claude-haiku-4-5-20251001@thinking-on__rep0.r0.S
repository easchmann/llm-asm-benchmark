.globl heat3d
heat3d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = pointer to A
    # %rcx = pointer to B
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12         # r12 = tsteps
    mov %rsi, %r13         # r13 = n
    mov %rdx, %r14         # r14 = A
    mov %rcx, %r15         # r15 = B
    
    # Set up constants on stack
    movq $0x3fc0000000000000, %rax  # 0.125
    movq %rax, (%rsp)
    movq $0x4018000000000000, %rax  # 6.0
    movq %rax, 8(%rsp)
    
    # Load constants into xmm registers
    movsd (%rsp), %xmm14    # xmm14 = 0.125
    movsd 8(%rsp), %xmm13   # xmm13 = 6.0
    
    test %r12, %r12
    jle .done
    
.timestep_loop:
    # First pass: update B from A
    mov $1, %r8
    lea -1(%r13), %r9       # r9 = n - 1
    
.pass1_i:
    cmp %r9, %r8
    jge .pass1_i_end
    
    mov $1, %r10
.pass1_j:
    cmp %r9, %r10
    jge .pass1_j_end
    
    # Precompute base = (i*n + j)*n
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    
    mov $1, %r11
.pass1_k:
    cmp %r9, %r11
    jge .pass1_k_end
    
    # Current index
    lea (%rax, %r11), %rbx
    
    # Load central point A[i,j,k]
    movsd (%r14, %rbx, 8), %xmm0
    
    # A[i-1,j,k]
    mov %r8, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14, %rcx, 8), %xmm1
    
    # A[i+1,j,k]
    mov %r8, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    # A[i,j-1,k]
    mov %r8, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    # A[i,j+1,k]
    mov %r8, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14, %rcx, 8), %xmm4
    
    # A[i,j,k-1]
    lea -1(%rbx), %rcx
    movsd (%r14, %rcx, 8), %xmm5
    
    # A[i,j,k+1]
    lea 1(%rbx), %rcx
    movsd (%r14, %rcx, 8), %xmm6
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (sum_neighbors - 6*A[i,j,k])
    movsd %xmm0, %xmm7
    mulsd %xmm13, %xmm7
    subsd %xmm7, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, (%r15, %rbx, 8)
    
    inc %r11
    jmp .pass1_k
    
.pass1_k_end:
    inc %r10
    jmp .pass1_j
    
.pass1_j_end:
    inc %r8
    jmp .pass1_i
    
.pass1_i_end:
    
    # Second pass: update A from B
    mov $1, %r8
    lea -1(%r13), %r9
    
.pass2_i:
    cmp %r9, %r8
    jge .pass2_i_end
    
    mov $1, %r10
.pass2_j:
    cmp %r9, %r10
    jge .pass2_j_end
    
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    
    mov $1, %r11
.pass2_k:
    cmp %r9, %r11
    jge .pass2_k_end
    
    lea (%rax, %r11), %rbx
    
    movsd (%r15, %rbx, 8), %xmm0
    
    # B[i-1,j,k]
    mov %r8, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15, %rcx, 8), %xmm1
    
    # B[i+1,j,k]
    mov %r8, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    
    # B[i,j-1,k]
    mov %r8, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15, %rcx, 8), %xmm3
    
    # B[i,j+1,k]
    mov %r8, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15, %rcx, 8), %xmm4
    
    # B[i,j,k-1]
    lea -1(%rbx), %rcx
    movsd (%r15, %rcx, 8), %xmm5
    
    # B[i,j,k+1]
    lea 1(%rbx), %rcx
    movsd (%r15, %rcx, 8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    movsd %xmm0, %xmm7
    mulsd %xmm13, %xmm7
    subsd %xmm7, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, (%r14, %rbx, 8)
    
    inc %r11
    jmp .pass2_k
    
.pass2_k_end:
    inc %r10
    jmp .pass2_j
    
.pass2_j_end:
    inc %r8
    jmp .pass2_i
    
.pass2_i_end:
    
    dec %r12
    jnz .timestep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
