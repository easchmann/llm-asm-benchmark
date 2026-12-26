# spmv - Sparse Matrix-Vector multiplication (CSR format)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V):
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y
#
.globl spmv
.type spmv, @function

spmv:
    # Load y pointer (7th arg) from stack
    # The stack layout on entry (System V):
    #   [rsp+0] = return address (6 bytes padding + 8 bytes for 64-bit)
    #   Actually on entry:
    #   [rsp+0] = 6 bytes of padding + 2 bytes (or just the lower 8 bytes)
    #   [rsp+8] = y (7th argument)
    #
    # But wait - in System V, the 7th argument is at [rsp+8] ONLY if 
    # there are 6 or fewer register arguments. Let me reconsider.
    #
    # For 7 arguments:
    #   Args 1-6 go in rdi, rsi, rdx, rcx, r8, r9
    #   Arg 7 goes in [rsp+8] (after the return address)
    #
    # So on entry, [rsp+0] = return address, [rsp+8] = y
    #
    movq    8(%rsp), %r10        # r10 = y

    # rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y

    # r12 = pointer to current rowptr entry (starts at rowptr)
    # r13 = pointer to current y entry (starts at y)
    # r14 = end of inner loop (rowptr[i+1])
    # r11 = temporary for col[k]

    movq    %rdx, %r12           # r12 = rowptr pointer
    movq    %r10, %r13           # r13 = y pointer

outer_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    # k = rowptr[i]
    # end = rowptr[i+1]
    movq    (%r12), %rax         # rax = rowptr[i] = k
    movq    8(%r12), %r14        # r14 = rowptr[i+1] = end

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop: while k < end
.Linner_loop:
    cmpq    %r14, %rax
    jge     .Linner_done

    # Load col[k]
    movq    (%rcx, %rax, 8), %r11  # r11 = col[k]

    # Load val[k]
    movsd   (%r8, %rax, 8), %xmm1  # xmm1 = val[k]

    # Load x[col[k]]
    movsd   (%r9, %r11, 8), %xmm2  # xmm2 = x[col[k]]

    # Multiply: xmm1 = val[k] * x[col[k]]
    mulsd   %xmm2, %xmm1

    # Add to sum
    addsd   %xmm1, %xmm0

    # k++
    incq    %rax

    jmp     .Linner_loop

.Linner_done:
    # Store y[i] = sum
    movsd   %xmm0, (%r13)

    # Advance pointers
    addq    $8, %r12             # next rowptr entry
    addq    $8, %r13             # next y entry

    # Decrement row counter
    decq    %rdi

    jmp     outer_loop

.Ldone:
    ret

.size spmv, .-spmv
