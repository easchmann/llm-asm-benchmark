	.text
	.globl gemver
	.type gemver, @function

gemver:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = alpha (in xmm0 actually? No, doubles are passed in XMM registers)
    # Let's check: the function signature has many parameters.
    # void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
    # Parameters:
    # 1. n (long) -> rdi
    # 2. alpha (double) -> xmm0
    # 3. beta (double) -> xmm1
    # 4. A (double*) -> rdx
    # 5. u1 (const double*) -> rcx
    # 6. v1 (const double*) -> r8
    # 7. u2 (const double*) -> r9
    # 8. v2 (const double*) -> [stack + 8]
    # 9. w (double*) -> [stack + 16]
    # 10. x (double*) -> [stack + 24]
    # 11. y (const double*) -> [stack + 32]
    # 12. z (const double*) -> [stack + 40]
    
    # We need to save callee-saved registers we use.
    # We'll use r10-r15 for pointers and loop variables.
    # We need to preserve r12, r13, r14, r15, rbx, and any xmm we use for state.
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Save xmm registers if we use them for state across function calls (none here)
    # We'll use xmm registers for computation.
    
    # Load parameters from stack
    # First 3 integer/pointer args are in rdx, rcx, r8, r9
    # But wait: n is in rdi, alpha in xmm0, beta in xmm1
    # A is 4th param -> rdx
    # u1 is 5th -> rcx
    # v1 is 6th -> r8
    # u2 is 7th -> r9
    # v2 is 8th -> [rbp+8+16+40] ? Let's calculate stack offsets.
    # After prologue, rsp is aligned. The stack arguments start at rbp+16 (after saved rbx, r12-r15, and rbp)
    # Actually, let's just use rbp offsets.
    # rbp+0: old rbp
    # rbp-8: rbx
    # rbp-16: r12
    # rbp-24: r13
    # rbp-32: r14
    # rbp-40: r15
    # The stack arguments are at rbp+8, rbp+16, rbp+24, rbp+32, rbp+40, rbp+48
    # Parameter 8 (v2) is at rbp+8
    # Parameter 9 (w) is at rbp+16
    # Parameter 10 (x) is at rbp+24
    # Parameter 11 (y) is at rbp+32
    # Parameter 12 (z) is at rbp+40
    
    mov %rdi, %r10    # r10 = n
    movapd %xmm0, (%rsp)   # save alpha temporarily? Or just keep in xmm0
    movapd %xmm1, 16(%rsp) # save beta temporarily
    mov %rdx, %r11    # r11 = A
    mov %rcx, %r12    # r12 = u1
    mov %r8, %r13     # r13 = v1
    mov %r9, %r14     # r14 = u2
    mov 8(%rbp), %r15   # r15 = v2
    mov 16(%rbp), %rbx  # rbx = w
    mov 24(%rbp), %rcx  # rcx = x (reuse rcx)
    mov 32(%rbp), %r8   # r8 = y
    mov 40(%rbp), %r9   # r9 = z
    
    # Now we have:
    # r10 = n
    # r11 = A
    # r12 = u1
    # r13 = v1
    # r14 = u2
    # r15 = v2
    # rbx = w
    # rcx = x
    # r8 = y
    # r9 = z
    # alpha is in (%rsp), beta in 16(%rsp)
    # But we can also just keep alpha and beta in xmm registers by reloading them.
    
    # Let's set up the stack properly. We need to align rsp to 16 bytes.
    # After our pushes, let's check alignment.
    
    # Step 1: Update A
    # for i = 0 to n-1:
    #   for j = 0 to n-1:
    #     A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]
    
    # This is a matrix update: A += u1 * v1^T + u2 * v2^T
    # We can do this row by row.
    # For each row i, we compute:
    #   A[i][j] += u1[i] * v1[j] + u2[i] * v2[j] for all j
    
    # Let's do it with scalar or vectorized operations.
    # Since we can use AVX2, let's process 4 doubles at a time (32 bytes = 256 bits).
    
    # First, let's handle the A update.
    # i loop
    mov $0, %r10  # reuse r10 as i
.Lrow_loop_start:
    cmp %r10, %r11  # wait, r11 is A. We need n. Let's use a different register for n.
    # I made a mistake. Let me reassign registers.
    
    # Let me restart register allocation more carefully.
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Reload n and pointers
    mov %rdi, %r10    # r10 = n (save it)
    mov %rdx, %r11    # r11 = A
    mov %rcx, %r12    # r12 = u1
    mov %r8, %r13     # r13 = v1
    mov %r9, %r14     # r14 = u2
    mov 8(%rbp), %r15   # r15 = v2
    mov 16(%rbp), %rbx  # rbx = w
    mov 24(%rbp), %r12  # r12 = x (overwrite u1, we're done with it for now? No, we need u1 later)
    # Oops, I reused r12. Let me be more careful.
    
    # Let me use different registers.
    # rdi = n
    # rdx = A
    # rcx = u1
    # r8 = v1
    # r9 = u2
    # [rbp+8] = v2
    # [rbp+16] = w
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z
    
    # Let's just use stack to save what we need.
    
    # Actually, let's do this step by step with clear register usage.
    
    # For the A update, we need:
    # - n (r10)
    # - A (r11)
    # - u1, u2 (for each i)
    # - v1, v2 (for each j)
    
    # Let's save alpha and beta first in xmm registers we can reuse later.
    # alpha is in xmm0, beta in xmm1. We can keep them in xmm0 and xmm1 throughout.
    
    # Step 1: A update
    # A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    
    # Use r10 for n, r11 for A base, r12 for u1 base, r13 for v1 base, r14 for u2 base, r15 for v2 base
    mov %rdi, %r10    # r10 = n
    mov %rdx, %r11    # r11 = A
    mov %rcx, %r12    # r12 = u1
    mov %r8, %r13     # r13 = v1
    mov %r9, %r14     # r14 = u2
    mov 8(%rbp), %r15   # r15 = v2
    
    # Loop over rows i
    xor %rax, %rax    # rax = i
.Lrow_i:
    cmp %r10, %rax
    jge .Ldone_row_i
    
    # Load u1[i] and u2[i]
    movsd (%r12, %rax, 8), %xmm6   # xmm6 = u1[i]
    movsd (%r14, %rax, 8), %xmm7   # xmm7 = u2[i]
    
    # For this row, we need to update A[i*n + j] for j = 0 to n-1
    # A[i][j] = A[i*n + j]
    # Let's compute the base pointer for row i of A
    imul %r10, %rax     # rax = i * n
    mov %rax, %rcx      # rcx = offset in elements
    lea (%r11, %rcx, 8), %rdx   # rdx = pointer to A[i][0]
    
    # Now loop over j
    xor %r8, %r8        # r8 = j
.Lrow_j:
    cmp %r10, %r8
    jge .Lnext_i
    
    # Load v1[j] and v2[j]
    movsd (%r13, %r8, 8), %xmm0   # xmm0 = v1[j]
    movsd (%r15, %r8, 8), %xmm1   # xmm1 = v2[j]
    
    # Compute u1[i] * v1[j] + u2[i] * v2[j]
    # xmm6 = u1[i], xmm7 = u2[i]
    # result = u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm0, %xmm6   # xmm6 = u1[i] * v1[j]
    mulsd %xmm1, %xmm7   # xmm7 = u2[i] * v2[j]
    addsd %xmm7, %xmm6   # xmm6 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # A[i][j] += result
    addsd %xmm6, (%rdx, %r8, 8)
    
    inc %r8
    jmp .Lrow_j
.Lnext_i:
    inc %rax
    jmp .Lrow_i
.Ldone_row_i:
    
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # This is x += beta * (A^T * y)
    # A^T * y means: for each i, sum over j of A[j][i] * y[j]
    # A[j][i] is at A[j*n + i]
    
    # We need x, A, y, beta
    # x is at [rbp+24], y is at [rbp+32]
    mov 24(%rbp), %r12    # r12 = x
    mov 32(%rbp), %r13    # r13 = y
    # r11 = A, r10 = n, beta is in xmm1... wait, we overwrote xmm0 and xmm1.
    # Let's reload beta.
    movapd 16(%rsp), %xmm1   # reload beta
    
    # For each i:
    #   sum = 0
    #   for j = 0 to n-1:
    #     sum += A[j*n + i] * y[j]
    #   x[i] += beta * sum
    
    xor %rax, %rax    # rax = i
.Lx_loop_i:
    cmp %r10, %rax
    jge .Ldone_x_i
    
    # Initialize sum to 0
    xorpd %xmm6, %xmm6   # xmm6 = sum
    
    # Inner loop over j
    xor %rcx, %rcx    # rcx = j
.Lx_loop_j:
    cmp %r10, %rcx
    jge .Lx_j_done
    
    # A[j*n + i] is at A + j*n + i
    # We need to compute j*n + i
    # Let's precompute i*n... no, we need j*n + i for each j.
    # This is A[j*n + i]
    
    # Compute j*n
    imul %r10, %rcx    # rcx = j * n
    add %rax, %rcx     # rcx = j*n + i
    # Load A[j*n + i]
    movsd (%r11, %rcx, 8), %xmm7   # xmm7 = A[j*n + i]
    # Load y[j]
    movsd (%r13, %rcx, 8), %xmm0   # xmm0 = y[j]
    # sum += A[j*n + i] * y[j]
    mulsd %xmm0, %xmm7   # xmm7 = A[j*n + i] * y[j]
    addsd %xmm7, %xmm6   # xmm6 += product
    
    inc %rcx
    jmp .Lx_loop_j
.Lx_j_done:
    # x[i] += beta * sum
    mulsd %xmm1, %xmm6   # xmm6 = beta * sum
    addsd %xmm6, (%r12, %rax, 8)   # x[i] += xmm6
    
    inc %rax
    jmp .Lx_loop_i
.Ldone_x_i:
    
    # Step 3: x[i] += z[i]
    # z is at [rbp+40]
    mov 40(%rbp), %r13    # r13 = z
    # r12 = x
    
    xor %rax, %rax    # rax = i
.Lz_loop:
    cmp %r10, %rax
    jge .Ldone_z
    
    addsd (%r13, %rax, 8), (%r12, %rax, 8)
    inc %rax
    jmp .Lz_loop
.Ldone_z:
    
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # w = w + alpha * (A * x)
    # A * x means: for each i, sum over j of A[i][j] * x[j]
    # A[i][j] is at A[i*n + j]
    
    # We need w, A, x, alpha
    # w is at [rbp+16], x is in r12, alpha is in... we need to reload it.
    mov 16(%rbp), %r13    # r13 = w
    # r12 = x, r11 = A, r10 = n
    movapd (%rsp), %xmm1   # reload alpha into xmm1
    
    xor %rax, %rax    # rax = i
.Lw_loop_i:
    cmp %r10, %rax
    jge .Ldone_w_i
    
    # Compute base pointer for row i of A
    imul %r10, %rax    # rax = i * n
    lea (%r11, %rax, 8), %rcx   # rcx = pointer to A[i][0]
    
    # Initialize sum
    xorpd %xmm6, %xmm6   # xmm6 = sum
    
    # Inner loop over j
    xor %r8, %r8        # r8 = j
.Lw_loop_j:
    cmp %r10, %r8
    jge .Lw_j_done
    
    # Load A[i][j] and x[j]
    movsd (%rcx, %r8, 8), %xmm7   # xmm7 = A[i][j]
    movsd (%r12, %r8, 8), %xmm0   # xmm0 = x[j]
    
    # sum += A[i][j] * x[j]
    mulsd %xmm0, %xmm7   # xmm7 = A[i][j] * x[j]
    addsd %xmm7, %xmm6   # xmm6 += product
    
    inc %r8
    jmp .Lw_loop_j
.Lw_j_done:
    # w[i] += alpha * sum
    mulsd %xmm1, %xmm6   # xmm6 = alpha * sum
    addsd %xmm6, (%r13, %rax, 8)   # w[i] += xmm6
    
    inc %rax
    jmp .Lw_loop_i
.Ldone_w_i:
    
    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
