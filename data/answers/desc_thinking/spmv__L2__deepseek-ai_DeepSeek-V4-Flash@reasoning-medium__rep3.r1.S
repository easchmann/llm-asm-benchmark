.globl spmv

// void spmv(long nrows, long ncols, const long *rowptr, const long *col,
//           const double *val, const double *x, double *y)
// Arguments:
//   rdi = nrows
//   rsi = ncols (unused)
//   rdx = rowptr
//   rcx = col
//   r8  = val
//   r9  = x
//   y   = at 8(%rsp)

.text
spmv:
    // Save callee-saved registers and load y pointer
    movq 8(%rsp), %r10              // r10 = y
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %r12                 // r12 = nrows
    xorl %edi, %edi                 // i = 0

.Lrow_loop:
    cmpq %r12, %rdi
    jge .Ldone

    // start = rowptr[i], end = rowptr[i+1]
    movq (%rdx,%rdi,8), %rax        // rax = start
    leaq 1(%rdi), %r11              // r11 = i+1
    movq (%rdx,%r11,8), %rbx        // rbx = end

    cmpq %rbx, %rax
    je .Lzero_row

    // sum = 0.0
    xorpd %xmm0, %xmm0
    movq %rax, %r11                 // k = start

.Lcol_loop:
    cmpq %rbx, %r11
    jge .Lstore_row

    movsd (%r8,%r11,8), %xmm1       // val[k]
    movq (%rcx,%r11,8), %r13        // col[k]
    movsd (%r9,%r13,8), %xmm2       // x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .Lcol_loop

.Lstore_row:
    movsd %xmm0, (%r10,%rdi,8)      // y[i] = sum
    incq %rdi
    jmp .Lrow_loop

.Lzero_row:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rdi,8)      // y[i] = 0.0
    incq %rdi
    jmp .Lrow_loop

.Ldone:
    popq %r13
    popq %r12
    popq %rbx
    ret
