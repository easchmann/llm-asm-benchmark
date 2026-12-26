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
    movq    8(%rsp), %r10        # r10 = y

    # rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y

    # Save callee-saved registers we will modify
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    subq    $0, %rsp             # align (no change)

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
    cmpq    %rax, %r14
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
    # Restore callee-saved registers
    addq    $0, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size spmv, .-spmv
