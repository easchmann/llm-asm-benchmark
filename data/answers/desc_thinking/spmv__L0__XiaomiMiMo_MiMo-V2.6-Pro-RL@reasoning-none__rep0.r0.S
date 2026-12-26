    .text
    .globl spmv
    .type spmv, @function

spmv:
    // Arguments:
    // rdi: nrows
    // rsi: ncols
    // rdx: rowptr (const long *)
    // rcx: col (const long *)
    // r8: val (const double *)
    // r9: x (const double *)
    // stack: y (double *)

    // System V AMD64 ABI: callee-saved: rbx, rbp, r12-r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    // Load y (7th argument)
    // Pushed 6 regs = 48 bytes. Sub 8 bytes = 8 bytes. Total 56 bytes.
    // y is at [original_sp + 8].
    // current_sp + 56 + 8 = current_sp + 64.
    movq    64(%rsp), %rbp

    xorq    %r12, %r12  // i = 0

    // Check if nrows <= 0 (safety)
    testq   %rdi, %rdi
    jle     .Lend

.Lrow_loop:
    // r13 = rowptr[i]
    movq    (%rdx, %r12, 8), %r13
    // r14 = rowptr[i+1]
    movq    8(%rdx, %r12, 8), %r14

    // s = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0

    cmpq    %r14, %r13
    jge     .Ldone_row  // Empty row

    // Prepare pointers for inner loop
    leaq    (%r8, %r13, 8), %rbx   // &val[k]
    leaq    (%rcx, %r13, 8), %r15  // &col[k]

.Linner_loop:
    movq    (%r15), %rax           // col[k]
    vmovsd  (%rbx), %xmm1          // val[k]
    vmulsd  (%r9, %rax, 8), %xmm1, %xmm1  // val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    // s += ...

    addq    $1, %r13
    addq    $8, %rbx
    addq    $8, %r15

    cmpq    %r14, %r13
    jl      .Linner_loop

.Ldone_row:
    // y[i] = s
    vmovsd  %xmm0, (%rbp, %r12, 8)

    // i++
    addq    $1, %r12
    cmpq    %rdi, %r12
    jl      .Lrow_loop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
