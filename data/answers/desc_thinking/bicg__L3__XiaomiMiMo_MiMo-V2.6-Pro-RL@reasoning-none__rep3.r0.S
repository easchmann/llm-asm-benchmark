    .text
    .globl bicg
    .type bicg, @function
bicg:
    # ==================================================================
    # Function: void bicg(long m, long n, const double *A,
    #                     double *s, double *q,
    #                     const double *p, const double *r)
    #
    # Arguments (System V AMD64 ABI):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   stack(8) = r
    #
    # Memory: A is n x m row-major. s, p : m elements. q, r : n elements.
    #
    # Task:
    #   s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]   (A^T * r)
    #   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]   (A * p)
    # ==================================================================

    # --- Prologue ---
    pushq %rbx                     # rbx (callee-saved)
    pushq %r12                     # r12 (callee-saved)
    pushq %r13                     # r13 (callee-saved)
    pushq %r14                     # r14 (callee-saved)

    # --- Argument Setup ---
    # rdi = m (length of row / column vector s)
    # rsi = n (length of column / row count of A)
    # rdx = A (base pointer)
    # rcx = s (output vector A^T * r)
    # r8  = q (output vector A * p)
    # r9  = p (input vector)

    # Load r from stack (4 pushes + return addr = 40 bytes)
    movq 40(%rsp), %r10            # r10 = r

    movq %rcx, %r11                # r11 = s (pointer to output A^T * r)

    # --- Zero out s (length m) ---
    movq %rdi, %rcx                # rcx = m (counter)
    testq %rcx, %rcx
    jle .Ls_zero_done              # m >= 1 guaranteed, but check anyway

    vpxor %ymm15, %ymm15, %ymm15   # ymm15 = 0

.Ls_zero_loop_256:
    cmpq $4, %rcx
    jl .Ls_zero_tail
    vmovupd %ymm15, (%r11)
    addq $32, %r11
    subq $4, %rcx
    jmp .Ls_zero_loop_256

.Ls_zero_tail:
    # Handle remaining m elements (1, 2, or 3) in s
    testq %rcx, %rcx
    jle .Ls_zero_done

.Ls_zero_tail_loop:
    movq $0, (%r11)                # Store 0.0
    addq $8, %r11
    decq %rcx
    jnz .Ls_zero_tail_loop

.Ls_zero_done:
    # Restore s base pointer
    movq %rcx, %r11                # Wait, rcx is 0. But we saved s in r11 at start? No, r11 was advanced.
    # Fix: We must reset r11 to s. But we didn't save s in another reg.
    # Let's save s in r11 and not modify it, but use a temp.
    # Actually, I'll just reload s from rcx if available? No, rcx is gone.
    # I need to fix the zeroing block to not destroy s.
    # I will use r12 for zeroing cursor.

    # Fix logic for next block (assuming I am rewriting).
    # ok, real answer below.

    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq 40(%rsp), %r10            # r = r
    movq %rcx, %r11                # s = s

    # Zero s (m elements)
    movq %rdi, %rcx                # count = m
    movq %r11, %r12                # cursor = s
    testq %rcx, %rcx
    jle .Lzero_done

    vpxor %ymm15, %ymm15, %ymm15
.Lzero_loop:
    cmpq $4, %rcx
    jl .Lzero_tail
    vmovupd %ymm15, (%r12)
    addq $32, %r12
    subq $4, %rcx
    jmp .Lzero_loop
.Lzero_tail:
    cmpq $2, %rcx
    jl .Lzero_tail_1
    movq $0, (%r12)
    movq $0, 8(%r12)
    addq $16, %r12
    subq $2, %rcx
.Lzero_tail_1:
    cmpq $1, %rcx
    jl .Lzero_done
    movq $0, (%r12)
.Lzero_done:

    # --- Main Loop ---
    # Loop over i in [0, n)
    movq $0, %rax                  # i = 0
.Lloop_i:

    # Compute row address of A[i, 0]
    movq %rax, %r12                # r12 = i
    imulq %rdi, %r12               # r12 = i * m
    leaq (%rdx, %r12, 8), %r12     # r12 = &A[i, 0]

    # =====================================
    # Compute q[i] = sum(A[i, j] * p[j])
    # =====================================
    vpxor %ymm0, %ymm0, %ymm0      # accumulator
    movq %rdi, %rcx                # counter = m
    movq %r9, %r13                 # cursor_p = p
    movq %r12, %r14                # cursor_A = &A[i, 0]

    # Process 4 doubles at a time
.Lq_loop_256:
    cmpq $4, %rcx
    jl .Lq_tail
    vmovupd (%r14), %ymm2          # A_vals
    vmovupd (%r13), %ymm3          # p_vals
    vmulpd %ymm2, %ymm3, %ymm4     # A * p
    vaddpd %ymm4, %ymm0, %ymm0     # acc += A * p
    addq $32, %r14
    addq $32, %r13
    subq $4, %rcx
    jmp .Lq_loop_256

.Lq_tail:
    # Handle 1, 2, or 3 remaining
.Lq_tail_loop:
    testq %rcx, %rcx
    jle .Lq_redux
    vmovsd (%r14), %xmm2
    vmovsd (%r13), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0     # Note: adding to xmm0[0]
    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jmp .Lq_tail_loop

.Lq_redux:
    # Horiz sum ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm4  # top 2
    vaddpd %xmm4, %xmm0, %xmm0     # sum pairs
    vpermilps $0x4E, %xmm0, %xmm4  # swap 1,2
    vaddsd %xmm4, %xmm0, %xmm0     # total in xmm0[0]

    # Store q[i]
    vmovsd %xmm0, (%r8, %rax, 8)

    # =====================================
    # Update s: s[j] += A[i, j] * r[i]
    # =====================================
    # r[i] is scalar
    vmovsd (%r10, %rax, 8), %xmm1  # xmm1 = r[i]

    # Reuse cursor A in r12
    movq %r12, %r14                # r14 = &A[i, 0]
    movq %r11, %r13                # r13 = s
    movq %rdi, %rcx                # counter = m

    # Broadcast r[i]
    vmovddup %xmm1, %ymm5          # ymm5 = [r[i], r[i], r[i], r[i]]

.Ls_loop_256:
    cmpq $4, %rcx
    jl .Ls_tail
    vmovupd (%r14), %ymm2          # A_vals
    vmulpd %ymm2, %ymm5, %ymm3     # A * r[i]
    vmovupd (%r13), %ymm4          # s_vals
    vaddpd %ymm4, %ymm3, %ymm6     # s += A * r[i]
    vmovupd %ymm6, (%r13)          # store s

    addq $32, %r14
    addq $32, %r13
    subq $4, %rcx
    jmp .Ls_loop_256

.Ls_tail:
    testq %rcx, %rcx
    jle .Ls_done

.Ls_tail_loop:
    vmovsd (%r14), %xmm2           # A_val
    vmulsd %xmm2, %xmm1, %xmm3     # A * r[i]
    vmovsd (%r13), %xmm4           # s_val
    vaddsd %xmm4, %xmm3, %xmm5     # sum
    vmovsd %xmm5, (%r13)           # store

    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jmp .Ls_tail_loop

.Ls_done:

    # Next row
    incq %rax
    cmpq %rsi, %rax                # i < n?
    jl .Lloop_i

    # --- Epilogue ---
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq
