.globl mvt
mvt:
    # Arguments (System V x86-64 ABI):
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8 = y_2
    # %r9 = A
    
    pushq %rbx
    
    # First loop: x1[i] += sum_j A[i*n + j] * y_1[j]
    xorq %rbx, %rbx        # i = 0
    
.loop1:
    cmpq %rdi, %rbx
    jge .loop2_start
    
    pxor %xmm0, %xmm0      # accumulator = 0
    xorq %r10, %r10        # j = 0
    
.inner_loop1:
    cmpq %rdi, %r10
    jge .end_inner_loop1
    
    # Calculate offset i*n + j
    movq %rbx, %rax
    imulq %rdi, %rax
    addq %r10, %rax
    
    # Load A[i*n + j] and y_1[j], multiply and accumulate
    movsd (%r9, %rax, 8), %xmm1
    movsd (%rcx, %r10, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .inner_loop1
    
.end_inner_loop1:
    # x1[i] += accumulator
    movsd (%rsi, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %rbx, 8)
    
    incq %rbx
    jmp .loop1
    
.loop2_start:
    # Second loop: x2[i] += sum_j A[j*n + i] * y_2[j]
    xorq %rbx, %rbx        # i = 0
    
.loop2:
    cmpq %rdi, %rbx
    jge .end_function
    
    pxor %xmm0, %xmm0      # accumulator = 0
    xorq %r10, %r10        # j = 0
    
.inner_loop2:
    cmpq %rdi, %r10
    jge .end_inner_loop2
    
    # Calculate offset j*n + i
    movq %r10, %rax
    imulq %rdi, %rax
    addq %rbx, %rax
    
    # Load A[j*n + i] and y_2[j], multiply and accumulate
    movsd (%r9, %rax, 8), %xmm1
    movsd (%r8, %r10, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .inner_loop2
    
.end_inner_loop2:
    # x2[i] += accumulator
    movsd (%rdx, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %rbx, 8)
    
    incq %rbx
    jmp .loop2
    
.end_function:
    popq %rbx
    ret
