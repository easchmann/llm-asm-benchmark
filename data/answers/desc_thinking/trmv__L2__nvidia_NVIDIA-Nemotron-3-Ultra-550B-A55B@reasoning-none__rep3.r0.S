.text
.global trmv
.type trmv, @function
trmv:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)
    # System V AMD64: rdi, rsi, rdx, rcx, r8, r9 for first 6 args

    testq %rdi, %rdi
    jle .L_return

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp       # n
    movq %rsi, %r13       # L base
    movq %rdx, %r14       # x base
    movq %rcx, %r15       # y base

    # Main loop over i = 0 .. n-1
    xorq %rbx, %rbx       # i = 0

.L_outer_loop:
    # Check if we can process 4 elements with AVX
    movq %rbx, %rax
    subq %rbx, %rbp       # rax = i, rbp = n - i (remaining)
    # Actually, let's keep n in rbp and i in rbx
    # rbp = n, rbx = i
    # remaining = n - i
    movq %rbp, %rax
    subq %rbx, %rax       # rax = remaining
    cmpq $4, %rax
    jl .L_scalar_outer    # if remaining < 4, go to scalar cleanup for outer loop

    # ---- Vectorized outer loop (process 4 rows at a time) ----
    # We will compute y[i], y[i+1], y[i+2], y[i+3]
    # For each row k in 0..3, y[i+k] = sum_{j=0}^{i+k} L[(i+k)*n + j] * x[j]
    # We can split the sum into j=0..i-1 (common for all 4 rows) and j=i..i+k (triangular part)

    # Pointers for the 4 rows
    # Row i:   L + i*n
    # Row i+1: L + (i+1)*n
    # Row i+2: L + (i+2)*n
    # Row i+3: L + (i+3)*n

    # Precompute n*8 (row stride in bytes)
    leaq (%rbp,%rbp,4), %rsi        # rsi = 5*n
    leaq (%rsi,%rbp,2), %rsi        # rsi = 7*n? No, better: imul
    # Actually, let's compute row_stride = n * 8 once.
    # But n is in rbp. We can compute it once outside loop.
    # Let's restructure: compute row_stride_bytes = n * 8 in a register before loop.
    # Since we pushed registers, let's use r12 for row_stride_bytes.
    # We'll do this initialization before the loop.
    # For now, assume r12 holds row_stride_bytes.
    # We need to initialize it. Let's jump to init.

    jmp .L_init_stride

.L_vec_outer_loop:
    # rbx = i, rbp = n, r12 = row_stride_bytes, r13 = L, r14 = x, r15 = y
    # Process 4 rows: i, i+1, i+2, i+3

    # Load x[0..i-1] part: common for all 4 rows.
    # We'll accumulate dot products in ymm registers.
    vxorpd %ymm0, %ymm0, %ymm0  # acc for row i
    vxorpd %ymm1, %ymm1, %ymm1  # acc for row i+1
    vxorpd %ymm2, %ymm2, %ymm2  # acc for row i+2
    vxorpd %ymm3, %ymm3, %ymm3  # acc for row i+3

    # Pointers to start of each row
    movq %r13, %r8              # L base
    leaq (%r8,%rbx,8), %r8      # L + i (first element of row i)
    # Actually row i starts at L + i*n. So byte offset = i * n * 8 = i * row_stride_bytes
    imulq %r12, %rbx, %r8       # %r8 = i * row_stride_bytes
    addq %r13, %r8              # %r8 = L + i * row_stride (row i start)
    leaq (%r8,%r12), %r9        # row i+1
    leaq (%r9,%r12), %r10       # row i+2
    leaq (%r10,%r12), %r11      # row i+3

    # Inner loop over j = 0 to i-1, step 4 (AVX 256-bit = 4 doubles)
    # We need to load 4 x values, and 4 L values from each of 4 rows.
    # x pointer: r14
    # Loop counter: j from 0 to i-1
    testq %rbx, %rbx
    jz .L_triangular_part     # if i==0, no common part

    movq %rbx, %rax           # rax = i (limit)
    xorq %rdx, %rdx           # j = 0

.L_common_inner:
    # Load x[j..j+3]
    vmovupd (%r14,%rdx,8), %ymm4

    # Load L[row_i + j], L[row_i+1 + j], etc.
    vmovupd (%r8,%rdx,8), %ymm5
    vmovupd (%r9,%rdx,8), %ymm6
    vmovupd (%r10,%rdx,8), %ymm7
    vmovupd (%r11,%rdx,8), %ymm8

    # Multiply and accumulate
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3

    addq $4, %rdx
    cmpq %rax, %rdx
    jl .L_common_inner

    # Handle remainder of common part (j from rdx to i-1)
    cmpq %rax, %rdx
    jge .L_triangular_part

.L_common_rem:
    movsd (%r14,%rdx,8), %xmm4
    mulsd (%r8,%rdx,8), %xmm4
    addsd %xmm4, %xmm0
    mulsd (%r9,%rdx,8), %xmm4
    addsd %xmm4, %xmm1
    mulsd (%r10,%rdx,8), %xmm4
    addsd %xmm4, %xmm2
    mulsd (%r11,%rdx,8), %xmm4
    addsd %xmm4, %xmm3
    incq %rdx
    cmpq %rax, %rdx
    jl .L_common_rem

.L_triangular_part:
    # Now handle the triangular part for each row separately
    # Row i:   j from i to i (1 element)
    # Row i+1: j from i to i+1 (2 elements)
    # Row i+2: j from i to i+2 (3 elements)
    # Row i+3: j from i to i+3 (4 elements)
    # We can do this with scalar code for simplicity, or vectorized.
    # Since it's small (max 4 elements per row), scalar is fine.

    # Row i: j = i
    movsd (%r14,%rbx,8), %xmm4
    mulsd (%r8,%rbx,8), %xmm4
    addsd %xmm4, %xmm0

    # Row i+1: j = i, i+1
    movsd (%r14,%rbx,8), %xmm4
    mulsd (%r9,%rbx,8), %xmm4
    addsd %xmm4, %xmm1
    movsd 8(%r14,%rbx,8), %xmm4
    mulsd 8(%r9,%rbx,8), %xmm4
    addsd %xmm4, %xmm1

    # Row i+2: j = i, i+1, i+2
    movsd (%r14,%rbx,8), %xmm4
    mulsd (%r10,%rbx,8), %xmm4
    addsd %xmm4, %xmm2
    movsd 8(%r14,%rbx,8), %xmm4
    mulsd 8(%r10,%rbx,8), %xmm4
    addsd %xmm4, %xmm2
    movsd 16(%r14,%rbx,8), %xmm4
    mulsd 16(%r10,%rbx,8), %xmm4
    addsd %xmm4, %xmm2

    # Row i+3: j = i, i+1, i+2, i+3
    movsd (%r14,%rbx,8), %xmm4
    mulsd (%r11,%rbx,8), %xmm4
    addsd %xmm4, %xmm3
    movsd 8(%r14,%rbx,8), %xmm4
    mulsd 8(%r11,%rbx,8), %xmm4
    addsd %xmm4, %xmm3
    movsd 16(%r14,%rbx,8), %xmm4
    mulsd 16(%r11,%rbx,8), %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%r14,%rbx,8), %xmm4
    mulsd 24(%r11,%rbx,8), %xmm4
    addsd %xmm4, %xmm3

    # Store results
    vmovsd %xmm0, (%r15,%rbx,8)
    vmovsd %xmm1, 8(%r15,%rbx,8)
    vmovsd %xmm2, 16(%r15,%rbx,8)
    vmovsd %xmm3, 24(%r15,%rbx,8)

    # Increment i by 4
    addq $4, %rbx
    cmpq %rbp, %rbx
    jl .L_vec_outer_loop

    # If we exit vectorized loop, rbx might be >= n, or we have 1,2,3 rows left.
    # The loop condition jl handles rbx < n. If rbx == n, done.
    # If rbx > n? We only enter if n-i >=4, so after adding 4, rbx <= n.
    # If rbx == n, done. If rbx < n, we have 1,2,3 rows left.
    # Fall through to scalar cleanup.

.L_scalar_outer:
    # Scalar loop for remaining rows (0 to 3 rows)
    cmpq %rbp, %rbx
    jge .L_done

.L_scalar_loop:
    # Compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    # i in rbx
    vxorpd %xmm0, %xmm0, %xmm0
    # Row start: L + i * row_stride_bytes
    imulq %r12, %rbx, %r8
    addq %r13, %r8          # r8 = L[i*n]
    xorq %rdx, %rdx         # j = 0
    cmpq %rbx, %rbp         # n vs i, but we need loop to i
    # Loop j=0 to i
    # We can vectorize this inner loop for large i, but for cleanup i is small? Not necessarily.
    # But since we are in cleanup, n is small or i is near n.
    # Let's just do a simple scalar loop for now. It's only up to 3 iterations of outer loop.
    # Actually, if n is large and not multiple of 4, the last few i are large (near n).
    # So inner loop can be long. We should vectorize the inner loop here too.
    # But for simplicity and code size, let's do scalar. Performance on last 3 rows is negligible.
    # However, correctness first.

.L_scalar_inner:
    movsd (%r14,%rdx,8), %xmm1
    mulsd (%r8,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    cmpq %rbx, %rdx
    jle .L_scalar_inner

    vmovsd %xmm0, (%r15,%rbx,8)
    incq %rbx
    cmpq %rbp, %rbx
    jl .L_scalar_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.L_init_stride:
    # Compute row_stride_bytes = n * 8
    leaq (%rbp,%rbp,4), %r12    # 5*n
    leaq (%r12,%rbp,2), %r12    # 5n + 2n = 7n? No.
    # n * 8 = n << 3
    movq %rbp, %r12
    shlq $3, %r12               # r12 = n * 8
    jmp .L_vec_outer_loop

.L_return:
    ret

.size trmv, .-trmv
