    .text
    .globl spmv
    .type spmv, @function

// void spmv(long nrows, long ncols, const long *rowptr, const long *col,
//           const double *val, const double *x, double *y)
// Arguments:
//   %rdi = nrows
//   %rsi = ncols
//   %rdx = rowptr
//   %rcx = col
//   %r8  = val
//   %r9  = x
//   8(%rsp) = y

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12              // r12 = nrows
    movq    %r8, %r13               // r13 = val
    movq    %r9, %r14               // r14 = x
    movq    %rdx, %r15              // r15 = rowptr
    movq    %rcx, %rbx              // rbx = col
    movq    8(%rbp), %rsi           // rsi = y (output)

    xorl    %r10d, %r10d            // i = 0

.Lrow_loop:
    cmpq    %r12, %r10              // while (i < nrows)
    jge     .Ldone

    // Load rowptr[i] and rowptr[i+1]
    movq    (%r15,%r10,8), %rax     // rax = rowptr[i]
    movq    8(%r15,%r10,8), %rcx    // rcx = rowptr[i+1]

    cmpq    %rax, %rcx
    je      .Lempty_row             // if empty, y[i] = 0.0

    // Initialize sum = 0.0
    xorpd   %xmm0, %xmm0           // xmm0 = 0.0

    movq    %rax, %r11             // k = rowptr[i]

.Lnnz_loop:
    cmpq    %rcx, %r11             // while (k < rowptr[i+1])
    jge     .Lrow_done

    // Load column index
    movq    (%rbx,%r11,8), %rdi    // rdi = col[k] (safe to clobber)

    // Load val[k] and x[col[k]]
    movsd   (%r13,%r11,8), %xmm1   // xmm1 = val[k]
    movsd   (%r14,%rdi,8), %xmm2   // xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1           // xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           // sum +=

    incq    %r11                    // k++
    jmp     .Lnnz_loop

.Lrow_done:
    movsd   %xmm0, (%rsi,%r10,8)   // y[i] = sum
    jmp     .Lnext_row

.Lempty_row:
    movq    $0, %rax
    movq    %rax, (%rsi,%r10,8)    // y[i] = 0.0

.Lnext_row:
    incq    %r10                    // i++
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spmv, .-spmv
