.section .text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    #   RDI = nrows
    #   RSI = ncols (unused)
    #   RDX = rowptr
    #   RCX = col
    #   R8  = val
    #   R9  = x
    #   [RSP+8] = y   (7th argument on stack)

    # Load y pointer (7th argument)
    mov     8(%rsp), %r10          # %r10 = y

    # Set up rowptr pointer (points to rowptr[i])
    mov     %rdx, %r11             # %r11 = rowptr base

    # Row loop: iterate nrows times
    test    %rdi, %rdi
    jle     .Lend_rows             # nrows >= 1 per spec, but be safe

.Lrow_loop:
    # Load start and end indices for this row
    mov     (%r11), %rax           # %rax = rowptr[i]   (start)
    mov     8(%r11), %rsi          # %rsi = rowptr[i+1] (end)
    add     $8, %r11               # advance rowptr pointer for next row

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Check if row is empty
    cmp     %rax, %rsi
    jle     .Linner_done           # skip inner loop if start >= end

.Linner_loop:
    # Load column index col[k]
    mov     (%rcx,%rax,8), %rdx    # %rdx = col[k]
    # Load matrix value val[k]
    movsd   (%r8,%rax,8), %xmm1    # %xmm1 = val[k]
    # Multiply by x[col[k]]
    mulsd   (%r9,%rdx,8), %xmm1    # %xmm1 = val[k] * x[col[k]]
    # Accumulate
    addsd   %xmm1, %xmm0
    # Next nonzero
    inc     %rax
    cmp     %rax, %rsi
    jl      .Linner_loop

.Linner_done:
    # Store result y[i]
    movsd   %xmm0, (%r10)
    add     $8, %r10               # advance y pointer

    # Next row
    dec     %rdi
    jnz     .Lrow_loop

.Lend_rows:
    ret
.size spmv, .-spmv
