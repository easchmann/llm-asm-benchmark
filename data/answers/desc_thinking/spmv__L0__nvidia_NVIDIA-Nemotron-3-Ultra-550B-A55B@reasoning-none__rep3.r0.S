.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 ABI:
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x
    # y is on stack at 8(%rsp)
    movq 8(%rsp), %r10          # r10 = y
    xorl %eax, %eax             # i = 0
    testq %rdi, %rdi            # if (nrows == 0) return
    jle .Lend

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx,%rax,8), %r11    # r11 = rowptr[i] (start)
    movq 8(%rdx,%rax,8), %r12   # r12 = rowptr[i+1] (end)

    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator = 0
    vxorpd %ymm2, %ymm2, %ymm2  # vector accumulator = 0
    vxorpd %ymm3, %ymm3, %ymm3  # vector accumulator = 0

    cmpq %r11, %r12             # if start >= end, row is empty
    jle .Lstore_row

    # Align 'val' pointer to 32 bytes for aligned loads
    movq %r8, %rsi              # rsi = val base
    leaq (%rsi,%r11,8), %rsi    # rsi = &val[start]
    movq %rsi, %r13             # r13 = current val pointer
    andq $31, %r13              # r13 = offset mod 32
    jz .Lvec_loop_entry

    # Scalar peel for alignment
    subq %r11, %r12             # r12 = remaining count (end - start)
    shrq $3, %r13               # r13 = elements to peel (bytes / 8)
    cmpq %r12, %r13
    cmova %r12, %r13            # r13 = min(peel, remaining)
    testq %r13, %r13
    jz .Lvec_loop_entry

.Lscalar_peel:
    movq (%rcx,%r11,8), %r14    # col_idx = col[k]
    vmovsd (%rsi), %xmm4        # v = val[k]
    vmulsd (%r9,%r14,8), %xmm4, %xmm4  # v *= x[col_idx]
    vaddsd %xmm4, %xmm0, %xmm0  # sum0 += v
    addq $1, %r11               # k++
    addq $8, %rsi               # val++
    decq %r13
    jnz .Lscalar_peel
    subq %r11, %r12             # update remaining count
    jz .Lhsum

.Lvec_loop_entry:
    # r12 = remaining elements
    # Process 4 elements per iteration (AVX2 256-bit = 4 doubles)
    shrq $2, %r12               # r12 = iteration count (remaining / 4)
    jz .Lremainder

.Lvec_loop:
    # Load 4 column indices
    vmovdqu (%rcx,%r11,8), %ymm4   # load 4 longs (32 bytes)
    vpmovsqb %ymm4, %xmm4          # convert 4x i64 -> 4x i32 (low 128 bits)
    # Note: vpmovsqb truncates. Indices must fit in 32-bit for vgatherdpd.
    # For large indices (>2^31), fallback to scalar is needed.
    # Assuming indices fit in 32-bit signed for vectorization.
    vcvtdq2pd %xmm4, %ymm4         # convert 4x i32 -> 2x f64 (low)
    # We need 4 doubles. vgatherdpd takes 64-bit indices in ymm.
    # Better: vpmovsqq %ymm4, %ymm4 (AVX512) not available.
    # Alternative: Load indices to GPRs and use scalar? Slow.
    # Best AVX2 approach: Use vpgatherdd with scaled indices? No vgatherdpd with 32-bit indices directly for 4 elements.
    # vgatherdpd requires 64-bit indices in ymm register.
    # We must construct 64-bit indices.
    # This is expensive in AVX2. Scalar loop is often better for indirect access.
    # Given the complexity and overhead of AVX2 gather for double (requires 64-bit indices),
    # and the fact that sparse matrices often have poor locality,
    # a scalar loop with software prefetch is typically optimal for SpMV.
    # Reverting to optimized scalar loop.

    jmp .Lscalar_fallback_start  # Skip dead vector code

.Lscalar_fallback_start:
    # We jumped here to skip the non-working vector code.
    # r11 = current k, r12 = remaining count (before /4), rsi = val ptr
    # Restore r12 (remaining count)
    movq 8(%rdx,%rax,8), %r12
    subq %r11, %r12
    jz .Lhsum

.Lscalar_loop:
    # Software prefetch next val and col (approx 64 bytes ahead)
    prefetcht0 64(%rsi)
    prefetcht0 64(%rcx,%r11,8)

    movq (%rcx,%r11,8), %r13      # col_idx
    vmovsd (%rsi), %xmm4          # load val
    vmulsd (%r9,%r13,8), %xmm4, %xmm4 # val * x[col_idx]
    vaddsd %xmm4, %xmm0, %xmm0    # accumulate
    addq $1, %r11
    addq $8, %rsi
    decq %r12
    jnz .Lscalar_loop

.Lhsum:
    # Horizontal sum of %xmm0 (only low 64 bits used)
    vmovsd %xmm0, (%r10,%rax,8)   # y[i] = sum

.Lstore_row:
    incq %rax                     # i++
    cmpq %rdi, %rax
    jl .Louter

.Lend:
    vzeroupper
    ret

.size spmv, .-spmv
