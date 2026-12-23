.section .text
.globl mvt

mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    testq %rdi, %rdi
    jle .done
    
    # Compute x1 = x1 + A * y_1
    xorq %r12, %r12         # i = 0
    
.loop_rows:
    cmpq %rdi, %r12
    jge .part2
    
    xorpd %xmm0, %xmm0     # accumulator = 0.0
    xorq %r13, %r13         # j = 0
    
.inner_loop1:
    cmpq %rdi, %r13
    jge .row_done
    
    # Compute linear index i*n + j
    movq %r12, %rax
    imulq %rdi, %rax
    addq %r13, %rax
    
    # Load A[i*n + j] and y_1[j]
    movsd (%r9, %rax, 8), %xmm1
    movsd (%rcx, %r13, 8), %xmm2
    
    # Accumulate: sum += A[i*n + j] * y_1[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r13
    jmp .inner_loop1
    
.row_done:
    # x1[i] += sum
    addsd (%rsi, %r12, 8), %xmm0
    movsd %xmm0, (%rsi, %r12, 8)
    incq %r12
    jmp .loop_rows
    
.part2:
    # Compute x2 = x2 + A^T * y_2
    xorq %r12, %r12         # j = 0 (column index)
    
.loop_cols:
    cmpq %rdi, %r12
    jge .done
    
    xorpd %xmm0, %xmm0     # accumulator = 0.0
    xorq %r13, %r13         # i = 0
    
.inner_loop2:
    cmpq %rdi, %r13
    jge .col_done
    
    # Compute linear index i*n + j
    movq %r13, %rax
    imulq %rdi, %rax
    addq %r12, %rax
    
    # Load A[i*n + j] and y_2[i]
    movsd (%r9, %rax, 8), %xmm1
    movsd (%r8, %r13, 8), %xmm2
    
    # Accumulate: sum += A[i*n + j] * y_2[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r13
    jmp .inner_loop2
    
.col_done:
    # x2[j] += sum
    addsd (%rdx, %r12, 8), %xmm0
    movsd %xmm0, (%rdx, %r12, 8)
    incq %r12
    jmp .loop_cols
    
.done:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
