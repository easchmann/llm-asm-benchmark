.text
.globl spmv
.type spmv, @function

// void spmv(long nrows, long ncols, const long *rowptr, const long *col,
//           const double *val, const double *x, double *y)
// System V AMD64: rdi=nrows, rsi=ncols (unused), rdx=rowptr, rcx=col,
//                 r8=val, r9=x,   y at 8(%rsp)

spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load base pointers
    movq %rdx, %r10            // rowptr
    movq %rcx, %r11            // col
    movq %r8, %r13             // val
    movq %r9, %r14             // x
    movq 48(%rsp), %r15        // y  (after 5 pushes, original 8(%rsp) moved to 48)

    movq %rdi, %rbx            // nrows
    xorl %r12d, %r12d          // i = 0

.Lrow_loop:
    cmpq %rbx, %r12            // i < nrows?
    jge .Ldone

    // rowptr[i] and rowptr[i+1]
    movq (%r10, %r12, 8), %rax // rax = rowptr[i]
    leaq 1(%r12), %rcx         // rcx = i+1
    movq (%r10, %rcx, 8), %rdx // rdx = rowptr[i+1]

    xorpd %xmm0, %xmm0         // sum = 0.0
    movq %rax, %rsi            // k = rowptr[i]

.Lnnz_loop:
    cmpq %rdx, %rsi            // k < rowptr[i+1]
    jge .Lrow_end

    movq (%r11, %rsi, 8), %rcx // col[k]
    movsd (%r13, %rsi, 8), %xmm1   // val[k]
    mulsd (%r14, %rcx, 8), %xmm1   // val[k] * x[col[k]]
    addsd %xmm1, %xmm0         // sum += product

    incq %rsi
    jmp .Lnnz_loop

.Lrow_end:
    movsd %xmm0, (%r15, %r12, 8)   // y[i] = sum
    incq %r12
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spmv, .-spmv
