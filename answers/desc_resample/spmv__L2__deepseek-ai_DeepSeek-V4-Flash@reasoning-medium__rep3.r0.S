    .text
    .globl  spmv
    .type   spmv, @function

// void spmv(long nrows, long ncols, const long *rowptr,
//           const long *col, const double *val,
//           const double *x, double *y)
//
// rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
// r8  = val,   r9  = x,    [rbp+16] = y

spmv:
    // Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load y (7th argument)
    movq    16(%rbp), %r10          // r10 = y

    // Row loop counter: i = 0
    xorq    %r12, %r12              // r12 = i

.Lrow_loop:
    cmpq    %rdi, %r12              // i < nrows?
    jge     .Ldone

    // Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %r12, 8), %r13   // r13 = start = rowptr[i]
    movq    8(%rdx, %r12, 8), %r14  // r14 = end   = rowptr[i+1]

    // Initialize sum = 0.0
    xorpd   %xmm0, %xmm0            // xmm0 = 0.0

    // Check if row is empty (start == end)
    cmpq    %r13, %r14
    je      .Lstore_y

    // Inner loop over nonzeros in row i
    movq    %r13, %r15              // r15 = j = start

.Linner_loop:
    cmpq    %r14, %r15              // j < end?
    jge     .Lend_inner

    // Load val[j]
    movsd   (%r8, %r15, 8), %xmm1   // xmm1 = val[j]

    // Load col[j]
    movq    (%rcx, %r15, 8), %rax   // rax = col[j]

    // Load x[col[j]]
    movsd   (%r9, %rax, 8), %xmm2   // xmm2 = x[col[j]]

    // sum += val[j] * x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r15
    jmp     .Linner_loop

.Lend_inner:
.Lstore_y:
    // y[i] = sum
    movsd   %xmm0, (%r10, %r12, 8)

    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   spmv, .-spmv
