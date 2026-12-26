/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Computes y = M x for CSR sparse matrix M.
 * System V AMD64 ABI: rdi=r nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val,
 * r9=x, [rsp+8]=y.
 */

.text
.globl spmv
.type spmv, @function
.p2align 4
spmv:
    // Prologue
    pushq   %rbp
    movq    %rsp, %rbp

    // Save callee-saved registers
    subq    $64, %rsp               // Allocate stack space for locals + alignment
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)

    // Unpack arguments
    movq    %rdi, %r12              // r12 = nrows
    movq    %rsi, %r13              // r13 = ncols
    movq    %rdx, %r14              // r14 = rowptr
    movq    %rcx, %r15              // r15 = col
    movq    %r8, -48(%rbp)          // -48(%rbp) = val
    movq    %r9, -56(%rbp)          // -56(%rbp) = x
    movq    16(%rbp), %rbx          // rbx = y (param on stack)

    xorq    %rax, %rax              // rax = row index i = 0

.Lrow_loop:
    cmpq    %r12, %rax
    jge     .Ldone

    // Load rowptr[i] and rowptr[i+1]
    movq    (%r14, %rax, 8), %rdi   // rdi = start = rowptr[i]
    movq    8(%r14, %rax, 8), %rdx  // rdx = end   = rowptr[i+1]

    cmpq    %rdi, %rdx
    jle     .Lempty_row             // if start >= end, empty row -> y[i] = 0.0

    // Set up pointers
    movq    -48(%rbp), %r8          // r8 = val
    movq    -56(%rbp), %r9          // r9 = x

    leaq    (%r8, %rdi, 8), %r8     // r8 = &val[start]
    leaq    (%r15, %rdi, 8), %rcx   // rcx = &col[start]

    xorpd   %xmm0, %xmm0            // xmm0 = acc = 0.0
    movq    %rdx, %rsi
    subq    %rdi, %rsi              // rsi = count = end - start

.Lcol_loop:
    cmpq    $0, %rsi
    je      .Lrow_done

    // Load column index and value
    movq    (%rcx), %rdi            // rdi = col[k]
    movsd   (%r8), %xmm1            // xmm1 = val[k]

    // Load x[col[k]]
    movsd   (%r9, %rdi, 8), %xmm2   // xmm2 = x[col[k]]

    // acc += val[k] * x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %r8                 // val++
    addq    $8, %rcx                // col++
    decq    %rsi
    jmp     .Lcol_loop

.Lrow_done:
    movsd   %xmm0, (%rbx, %rax, 8)  // y[i] = acc
    incq    %rax
    jmp     .Lrow_loop

.Lempty_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)  // y[i] = 0.0
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    // Restore callee-saved registers
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15

    // Epilogue
    movq    %rbp, %rsp
    popq    %rbp
    ret
