    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols,
#           const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Register mapping:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   r10 = y (pushed later) 

spmv:
    pushq %rbp
    movq  %rsp, %rbp

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r10 = y
    movq  40(%rbp), %r10   # y is the 7th argument (stack) => offset 40 from rbp

    # Zero out y[0..nrows-1]
    xorl  %eax, %eax
.Lzero_loop:
    cmpq  %rax, %rdi
    jle   .Lzero_done
    movq  $0, (%r10,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:

    # Outer loop over rows: for (i = 0; i < nrows; i++)
    xorl  %r12d, %r12d        # i = 0
.Lrow_loop:
    cmpq  %r12, %rdi
    jge   .Lrow_continue
    jmp   .Ldone
.Lrow_continue:

    # Load rowptr[i] and rowptr[i+1]
    movq  (%rdx,%r12,8), %r13   # r13 = rowptr[i]
    movq  8(%rdx,%r12,8), %r14  # r14 = rowptr[i+1]

    # If row empty, skip inner loop
    cmpq  %r13, %r14
    je    .Lnext_row

    # Inner loop over k = rowptr[i] .. rowptr[i+1]-1
    movq  %r13, %r15            # k = rowptr[i]
.Lcol_loop:
    cmpq  %r14, %r15
    jge   .Lnext_row

    # j = col[k]
    movq  (%rcx,%r15,8), %rbx   # rbx = col[k]

    # y[i] += val[k] * x[j]
    movsd (%r8,%r15,8), %xmm0   # val[k]
    movsd (%r9,%rbx,8), %xmm1   # x[j]
    mulsd %xmm1, %xmm0
    movsd (%r10,%r12,8), %xmm2  # y[i]
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r10,%r12,8)

    incq  %r15
    jmp   .Lcol_loop

.Lnext_row:
    incq  %r12
    jmp   .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size spmv, .-spmv
