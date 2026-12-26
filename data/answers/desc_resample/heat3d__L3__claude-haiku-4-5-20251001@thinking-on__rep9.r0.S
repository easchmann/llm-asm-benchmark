.text
.globl heat3d
.type heat3d, @function

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    test %rdi, %rdi
    jle .ret_heat3d
    
    # Precompute n and n*n for neighbor offset calculations
    mov %rsi, %r14        # r14 = n
    mov %rsi, %r15        # r15 = n
    imul %r15, %r15       # r15 = n*n
    
    xor %r8d, %r8d        # r8 = step counter
    
.step_loop:
    cmp %r8, %rdi
    jge .ret_heat3d
    
    # First pass: A -> B (source=A in r13, dest=B in r12)
    mov %rdx, %r13
    mov %rcx, %r12
    call .compute_pass
    
    # Second pass: B -> A (source=B in r13, dest=A in r12)
    mov %rcx, %r13
    mov %rdx, %r12
    call .compute_pass
    
    inc %r8
    jmp .step_loop

.ret_heat3d:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.compute_pass:
    # r13 = source array, r12 = dest array, r14 = n, r15 = n*n
    mov $1, %rbx          # i = 1
    lea -1(%r14), %r11    # limit = n-1
    
.i_loop:
    cmp %rbx, %r11
    jle .end_pass
    
    mov $1, %r9           # j = 1
    
.j_loop:
    cmp %r9, %r11
    jle .next_i
    
    mov $1, %r10          # k = 1
    
.k_loop:
    cmp %r10, %r11
    jle .next_j
    
    # Compute linear index: (i*n + j)*n + k
    mov %rbx, %rax
    imul %r14, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    mov %rax, %rsi        # rsi = linear index
    
    # Load center value
    movsd (%r13, %rsi, 8), %xmm1
    
    # Initialize sum of neighbors to 0
    xorpd %xmm0, %xmm0
    
    # Add src[i-1,j,k] at index (rsi - n*n)
    mov %rsi, %rax
    sub %r15, %rax
    addsd (%r13, %rax, 8), %xmm0
    
    # Add src[i+1,j,k] at index (rsi + n*n)
    mov %rsi, %rax
    add %r15, %rax
    addsd (%r13, %rax, 8), %xmm0
    
    # Add src[i,j-1,k] at index (rsi - n)
    mov %rsi, %rax
    sub %r14, %rax
    addsd (%r13, %rax, 8), %xmm0
    
    # Add src[i,j+1,k] at index (rsi + n)
    mov %rsi, %rax
    add %r14, %rax
    addsd (%r13, %rax, 8), %xmm0
    
    # Add src[i,j,k-1] at index (rsi - 1)
    mov %rsi, %rax
    sub $1, %rax
    addsd (%r13, %rax, 8), %xmm0
    
    # Add src[i,j,k+1] at index (rsi + 1)
    mov %rsi, %rax
    add $1, %rax
    addsd (%r13, %rax, 8), %xmm0
    
    # xmm0 = sum of 6 neighbors
    # xmm1 = center value
    # Compute: result = 0.25 * center + 0.125 * sum_neighbors
    mulsd .c25(%rip), %xmm1
    mulsd .c125(%rip), %xmm0
    addsd %xmm1, %xmm0
    
    # Store result at dest[rsi]
    movsd %xmm0, (%r12, %rsi, 8)
    
    inc %r10
    jmp .k_loop
    
.next_j:
    inc %r9
    jmp .j_loop
    
.next_i:
    inc %rbx
    jmp .i_loop
    
.end_pass:
    ret

.data
.align 8
.c25:
    .double 0.25
.c125:
    .double 0.125
