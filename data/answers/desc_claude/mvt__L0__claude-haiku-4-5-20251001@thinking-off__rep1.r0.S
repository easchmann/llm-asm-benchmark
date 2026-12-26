.globl mvt
.type mvt, @function

mvt:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13     # r13 = x1
    mov %rdx, %r14     # r14 = x2
    mov %rcx, %r15     # r15 = y_1
    # r8 already contains y_2
    # r9 already contains A
    
    # Check if n <= 0
    cmp $0, %r12
    jle .done
    
    # First loop: x1[i] += A[i*n + j] * y_1[j]
    xor %rbx, %rbx      # rbx = i (outer loop counter)
    
.loop1_i:
    cmp %rbx, %r12
    jle .loop1_done
    
    # Load x1[i]
    movsd (%r13, %rbx, 8), %xmm0
    
    xor %rax, %rax      # rax = j (inner loop counter)
    
.loop1_j:
    cmp %rax, %r12
    jle .loop1_j_done
    
    # Calculate A[i*n + j] offset: (i*n + j)*8
    mov %rbx, %r10
    imul %r12, %r10     # r10 = i*n
    add %rax, %r10      # r10 = i*n + j
    
    # Load A[i*n + j]
    movsd (%r9, %r10, 8), %xmm1
    
    # Load y_1[j]
    movsd (%r15, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop1_j
    
.loop1_j_done:
    # Store x1[i]
    movsd %xmm0, (%r13, %rbx, 8)
    
    inc %rbx
    jmp .loop1_i
    
.loop1_done:
    
    # Second loop: x2[i] += A[j*n + i] * y_2[j]
    xor %rbx, %rbx      # rbx = i (outer loop counter)
    
.loop2_i:
    cmp %rbx, %r12
    jle .loop2_done
    
    # Load x2[i]
    movsd (%r14, %rbx, 8), %xmm0
    
    xor %rax, %rax      # rax = j (inner loop counter)
    
.loop2_j:
    cmp %rax, %r12
    jle .loop2_j_done
    
    # Calculate A[j*n + i] offset: (j*n + i)*8
    mov %rax, %r10
    imul %r12, %r10     # r10 = j*n
    add %rbx, %r10      # r10 = j*n + i
    
    # Load A[j*n + i]
    movsd (%r9, %r10, 8), %xmm1
    
    # Load y_2[j]
    movsd (%r8, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop2_j
    
.loop2_j_done:
    # Store x2[i]
    movsd %xmm0, (%r14, %rbx, 8)
    
    inc %rbx
    jmp .loop2_i
    
.loop2_done:
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
