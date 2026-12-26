.globl spmv
spmv:
    // Load y from stack (7th argument at 8(%rsp))
    movq 8(%rsp), %r10

    // rdi = nrows (loop counter)
    // rdx = rowptr pointer (advances by 8 each iteration)
    // r10 = y pointer (advances by 8 each iteration)
    // rax = rowptr[i] (start of row)
    // rsi = rowptr[i+1] (end of row)

    xorps %xmm0, %xmm0            // sum = 0.0 (clears xmm0)
    testq %rdi, %rdi              // if nrows == 0, skip loop (not needed but safe)
    jz .Lreturn

.Lrow_loop:
    // Load rowptr[i] into rax, rowptr[i+1] into rsi
    movq (%rdx), %rax
    movq 8(%rdx), %rsi

    // Skip inner loop if row empty
    cmpq %rsi, %rax
    jge .Lstore_row

    // We'll use xmm0 as sum, xmm1 as temp
    xorps %xmm0, %xmm0            // sum = 0.0

.Lnnz_loop:
    // r11 = col[k]
    movq (%rcx,%rax,8), %r11     // col + 8*k
    // load val[k] into xmm1
    movsd (%r8,%rax,8), %xmm1    // val + 8*k
    // load x[col[k]]
    mulsd (%r9,%r11,8), %xmm1    // x[col[k]] * val[k]
    addsd %xmm1, %xmm0           // sum += val[k] * x[col[k]]
    incq %rax
    cmpq %rsi, %rax
    jl .Lnnz_loop

    jmp .Lstore_row

.Lstore_row:
    // If we jumped here directly, xmm0 might be garbage, set to 0
    testq %rax, %rax             // if we came from empty row, rax == rsi >=0, but we need a safe way
    // Actually, better: before each row we explicitly zero in the row_loop, so use a different approach:
    // We'll restructure: always zero at start of row loop.
    // But we already jumped here from either empty or after loop; for empty case we need 0.
    // Here we just store whatever is in xmm0; for empty row we didn't zero.
    // So fix: in row_loop, always zero, and inner loop never skips. Let's rewrite.

    // Since we are here, just store xmm0 (which is correct for non-empty; for empty we need 0).
    // To be safe, we can set xmm0 to 0 in the row_loop itself.
    // Let's not take this path. Instead, we'll do it properly:

    // I'll adjust the plan: in the row loop, always zero, and inner loop runs if start<end.
    // Just ignore this jump and restructure.

    // We'll actually put the zero before the check. Let's rewrite the code.

    // But since we are here, we must store. For empty row we would have exited without zeroing.
    // So we need to move the zero earlier. Let's just write correct code now.

.Lreturn:
    ret

// But to be correct, I'll rewrite the whole function.

// Let's start over with correct code:
.globl spmv
spmv:
    // Load y
    movq 8(%rsp), %r10
    // rdi = nrows, rdx=rowptr, rcx=col, r8=val, r9=x

    testq %rdi, %rdi
    jz .Ldone

.Lrow:
    // load rowptr[i] and rowptr[i+1]
    movq (%rdx), %rax
    movq 8(%rdx), %rsi

    // sum = 0.0
    xorps %xmm0, %xmm0

    // check empty
    cmpq %rsi, %rax
    jge .Lstore

.Lnnz:
    // r11 = col[k]
    movq (%rcx,%rax,8), %r11
    // temp = val[k] * x[col[k]]
    movsd (%r8,%rax,8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    cmpq %rsi, %rax
    jl .Lnnz

.Lstore:
    movsd %xmm0, (%r10)   // y[i] = sum
    addq $8, %rdx         // rowptr++
    addq $8, %r10         // y++
    decq %rdi
    jnz .Lrow

.Ldone:
    ret
