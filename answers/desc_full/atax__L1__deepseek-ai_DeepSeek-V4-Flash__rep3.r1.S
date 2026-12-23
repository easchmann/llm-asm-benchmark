.globl atax
.type atax, @function

.text

// void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
// rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    // Save callee-saved registers and align stack
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp         // keep stack 16-byte aligned after pushes

    // Check if m <= 0 or n <= 0 (shouldn't happen per contract, but safe)
    cmpq $0, %rdi
    jle .L_done
    cmpq $0, %rsi
    jle .L_done

    // Zero out y[0..n-1]
    xorpd %xmm2, %xmm2    // zero double
    xorl %eax, %eax
.L_zero_y:
    cmpq %rax, %rsi
    jle .L_zero_y_done
    movsd %xmm2, (%r8,%rax,8)
    incq %rax
    jmp .L_zero_y
.L_zero_y_done:

    // Main loop over rows i
    movq %rdi, %r14        // r14 = m
    movq %rsi, %r15        // r15 = n
    movq $0, %r12          // r12 = i (row index)

.L_row_loop:
    cmpq %r14, %r12
    jge .L_done

    // Compute tmp[i] = sum_j A[i*n+j] * x[j]
    // r13 = j index
    xorq %r13, %r13
    xorpd %xmm0, %xmm0    // sum accumulator (scalar for simplicity)
    // Row pointer: A + i*n
    movq %r12, %rax
    imulq %r15, %rax
    leaq (%rdx,%rax,8), %rbx   // rbx = &A[i*n]

.L_col_sum:
    cmpq %r15, %r13
    jge .L_sum_done
    movsd (%rbx,%r13,8), %xmm1
    mulsd (%rcx,%r13,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .L_col_sum
.L_sum_done:
    // Store tmp[i]
    movsd %xmm0, (%r9,%r12,8)

    // Then for each j: y[j] += A[i*n+j] * tmp[i]
    xorq %r13, %r13
.L_y_update:
    cmpq %r15, %r13
    jge .L_row_done
    movsd (%rbx,%r13,8), %xmm1
    mulsd (%r9,%r12,8), %xmm1
    addsd (%r8,%r13,8), %xmm1
    movsd %xmm1, (%r8,%r13,8)
    incq %r13
    jmp .L_y_update
.L_row_done:
    incq %r12
    jmp .L_row_loop

.L_done:
    // Restore stack and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
