.globl jacobi2d
jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    # Load constant 0.2 into xmm15
    movabs $0x3fc999999999999a, %rax
    movq %rax, %xmm15
    
    xor %rbx, %rbx  # rbx = timestep counter
    
ts_loop:
    cmp %rbx, %r12
    jle ts_done
    
    # Phase 1: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
    mov $1, %r8
    
i_loop1:
    lea -1(%r13), %rax  # rax = n - 1
    cmp %rax, %r8
    jge i_loop1_end
    
    mov $1, %r9
    
j_loop1:
    cmp %rax, %r9
    jge j_loop1_end
    
    # Calculate index idx = i*n + j
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    
    # Accumulate: A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j]
    movsd (%r14,%r10,8), %xmm0
    
    lea -1(%r10), %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    lea 1(%r10), %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    mov %r10, %r11
    sub %r13, %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    mov %r10, %r11
    add %r13, %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r15,%r10,8)
    
    inc %r9
    jmp j_loop1
    
j_loop1_end:
    inc %r8
    jmp i_loop1
    
i_loop1_end:
    
    # Phase 2: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
    mov $1, %r8
    
i_loop2:
    lea -1(%r13), %rax  # rax = n - 1
    cmp %rax, %r8
    jge i_loop2_end
    
    mov $1, %r9
    
j_loop2:
    cmp %rax, %r9
    jge j_loop2_end
    
    # Calculate index idx = i*n + j
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    
    # Accumulate: B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j]
    movsd (%r15,%r10,8), %xmm0
    
    lea -1(%r10), %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    lea 1(%r10), %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    mov %r10, %r11
    sub %r13, %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    mov %r10, %r11
    add %r13, %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r14,%r10,8)
    
    inc %r9
    jmp j_loop2
    
j_loop2_end:
    inc %r8
    jmp i_loop2
    
i_loop2_end:
    
    inc %rbx
    jmp ts_loop
    
ts_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
