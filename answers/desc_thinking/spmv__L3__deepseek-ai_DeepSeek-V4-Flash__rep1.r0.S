.globl spmv

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col, %r8 = val, %r9 = x, 8(%rbp) = y

spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # alignment

    movq %rdi, %r14        # nrows
    movq %rsi, %r15        # ncols (unused for now)
    movq 16(%rbp), %r13    # y

    xorq %r12, %r12        # i = 0
.Lrow_loop:
    cmpq %r14, %r12
    jge .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx,%r12,8), %r10   # start = rowptr[i]
    movq 8(%rdx,%r12,8), %r11  # end = rowptr[i+1]

    vxorpd %ymm0, %ymm0, %ymm0 # sum = 0.0

    # Check if row is empty
    cmpq %r11, %r10
    jge .Lrow_empty

    # Loop over nnz in row
    movq %r10, %rbx          # k = start
.Lnnz_loop:
    cmpq %r11, %rbx
    jge .Lrow_done

    # get col index
    movq (%rcx,%rbx,8), %rax   # j = col[k]
    # load val[k]
    vmovsd (%r8,%rbx,8), %xmm1
    # load x[j]
    vmovsd (%r9,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq %rbx
    jmp .Lnnz_loop

.Lrow_done:
    # store sum to y[i]
    vmovsd %xmm0, (%r13,%r12,8)
    jmp .Lnext_row

.Lrow_empty:
    vmovsd %xmm0, (%r13,%r12,8)   # store zero

.Lnext_row:
    incq %r12
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
