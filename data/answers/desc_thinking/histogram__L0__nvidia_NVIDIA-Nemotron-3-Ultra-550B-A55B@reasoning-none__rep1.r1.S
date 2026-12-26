.text
.global histogram
.type histogram, @function

histogram:
.cfi_startproc
    /* Registers (System V AMD64 ABI):
     * rdi = n
     * rsi = data (const long*)
     * rdx = nbins
     * rcx = hist (long*)
     *
     * We will use callee-saved registers for loop invariants to avoid
     * spilling inside the hot loops.
     * rbx = n, r12 = data, r13 = nbins, r14 = hist
     */

    /* Save callee-saved registers */
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40

    /* Move arguments to callee-saved registers */
    movq %rdi, %rbx       /* n */
    movq %rsi, %r12       /* data */
    movq %rdx, %r13       /* nbins */
    movq %rcx, %r14       /* hist */

    /* ------------------------------------------------------------
     * Phase 1: Zero hist[0 .. nbins-1]
     * Use 128-bit SSE2 stores (movdqu) to write 2 longs per iteration.
     * SSE2 is guaranteed available on x86-64.
     * ------------------------------------------------------------ */
    movq %r13, %rax       /* rax = nbins */
    testq %rax, %rax
    jle .Lzero_done       /* nbins >= 1 per spec, but be safe */

    pxor %xmm0, %xmm0     /* xmm0 = 0 */

    movq %r14, %rdi       /* rdi = hist pointer (destination) */
    movq %rax, %rcx
    shrq $1, %rcx         /* rcx = nbins / 2 (number of 16-byte chunks) */
    jz .Lzero_remainder

.Lzero_loop:
    movdqu %xmm0, (%rdi)
    addq $16, %rdi
    decq %rcx
    jnz .Lzero_loop

.Lzero_remainder:
    /* If nbins is odd, store the last 8 bytes */
    testq $1, %rax
    jz .Lzero_done
    movq $0, (%rdi)

.Lzero_done:

    /* ------------------------------------------------------------
     * Phase 2: Histogram computation
     * for (i=0; i<n; i++) hist[data[i]]++
     * Scalar loop: random access pattern prevents effective vectorization
     * without scatter/gather (AVX2 gather has high latency/throughput cost).
     * ------------------------------------------------------------ */
    movq %rbx, %rax       /* rax = n */
    testq %rax, %rax
    jle .Lprocess_done

    movq %r12, %rsi       /* rsi = data pointer */
    movq %r14, %rdi       /* rdi = hist base */

.Lprocess_loop:
    movq (%rsi), %rdx     /* load data[i] (index) */
    /* data[i] is guaranteed 0 <= data[i] < nbins */
    incq (%rdi, %rdx, 8)  /* hist[index]++ */
    addq $8, %rsi
    decq %rax
    jnz .Lprocess_loop

.Lprocess_done:

    /* Restore callee-saved registers */
    popq %r14
    .cfi_def_cfa_offset 32
    popq %r13
    .cfi_def_cfa_offset 24
    popq %r12
    .cfi_def_cfa_offset 16
    popq %rbx
    .cfi_def_cfa_offset 8

    ret
.cfi_endproc
.size histogram, .-histogram
