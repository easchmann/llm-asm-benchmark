.section .text
.globl spmv
.type spmv, @function
spmv:
    # ------------------------------------------------------------
    # void spmv(long nrows, long ncols, const long *rowptr,
    #           const long *col, const double *val,
    #           const double *x, double *y)
    #
    # Register mapping (System V AMD64 ABI):
    # RDI = nrows
    # RSI = ncols (unused)
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # [RSP+8] = y (7th argument on stack)
    # ------------------------------------------------------------

    # Load y pointer from stack (8 bytes above return address)
    movq    8(%rsp), %r10          # %r10 = y (output vector pointer)

    # Copy rowptr to a cursor register (%r11) so we can advance it
    movq    %rdx, %r11             # %r11 = rowptr cursor

    # Test for zero rows (spec says nrows >= 1, but safe to check)
    testq   %rdi, %rdi
    jz      .L_return

.L_outer_loop:
    # Load start and end indices for current row
    movq    (%r11), %rax           # %rax = rowptr[i]   (start)
    movq    8(%r11), %rdx          # %rdx = rowptr[i+1] (end)
    addq    $8, %r11               # Advance rowptr cursor for next iteration

    # Zero accumulator (AVX: vxorpd zeros full YMM/ZMM upper bits)
    vxorpd  %xmm0, %xmm0, %xmm0    # %xmm0 = accumulator = 0.0

    # Initialize inner loop index
    movq    %rax, %rsi             # %rsi = k = start
    cmpq    %rdx, %rsi
    jge     .L_store_result        # Skip inner loop if row is empty (start == end)

.L_inner_loop:
    # Optional software prefetch for next cache line of val/col (64 bytes = 8 elements ahead)
    # prefetcht0 64(%r8,%rsi,8)
    # prefetcht0 64(%rcx,%rsi,8)

    # Load column index (col[k])
    movq    (%rcx,%rsi,8), %rax    # %rax = col[k]

    # Load matrix value (val[k])
    vmovsd  (%r8,%rsi,8), %xmm1    # %xmm1 = val[k]

    # Load vector element (x[col[k]])
    vmovsd  (%r9,%rax,8), %xmm2    # %xmm2 = x[col[k]]

    # Multiply and accumulate: acc += val[k] * x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1    # %xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # %xmm0 += %xmm1

    # Increment inner loop index and loop
    incq    %rsi
    cmpq    %rdx, %rsi
    jl      .L_inner_loop

.L_store_result:
    # Store result to y[i]
    vmovsd  %xmm0, (%r10)          # y[i] = accumulator
    addq    $8, %r10               # Advance y pointer

    # Decrement row counter and loop
    decq    %rdi
    jnz     .L_outer_loop

.L_return:
    ret

.size spmv, .-spmv
