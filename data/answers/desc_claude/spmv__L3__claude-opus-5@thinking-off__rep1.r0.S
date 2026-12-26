    .text
    .globl spmv
    .type spmv, @function

// void spmv(long nrows, long ncols, const long *rowptr, const long *col,
//           const double *val, const double *x, double *y)
//
// rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
// r8 = val, r9 = x, 8(%rsp) at entry = y

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
                                    // 6 pushes = 48 bytes
    movq    56(%rsp), %r10          // r10 = y

    testq   %rdi, %rdi
    jle     .Ldone

    movq    (%rdx), %r11            // p = rowptr[0]
    xorq    %rbx, %rbx              // i = 0

.Lrow_loop:
    movq    8(%rdx,%rbx,8), %rbp    // e = rowptr[i+1]
    leaq    (%rcx,%r11,8), %r12     // cp = &col[p]
    leaq    (%r8,%r11,8), %r13      // vp = &val[p]
    movq    %rbp, %r14
    subq    %r11, %r14              // n = e - p
    movq    %rbp, %r11              // p = e for next row

    vxorpd  %xmm0, %xmm0, %xmm0     // acc (scalar double in xmm0 low)
    testq   %r14, %r14
    jle     .Lstore

    cmpq    $4, %r14
    jl      .Ltail_init

    // ---- vector part: process 4 nonzeros per iteration ----
    vxorpd  %ymm4, %ymm4, %ymm4     // vector accumulator
    movq    %r14, %r15
    andq    $-4, %r15               // k = n & ~3

.Lvec_loop:
    // gather x[col[j..j+3]] manually (indices are 64-bit longs)
    movq    (%r12), %rax
    vmovsd  (%r9,%rax,8), %xmm5
    movq    8(%r12), %rax
    vmovhpd (%r9,%rax,8), %xmm5, %xmm5     // xmm5 = {x[c0], x[c1]}
    movq    16(%r12), %rax
    vmovsd  (%r9,%rax,8), %xmm6
    movq    24(%r12), %rax
    vmovhpd (%r9,%rax,8), %xmm6, %xmm6     // xmm6 = {x[c2], x[c3]}
    vinsertf128 $1, %xmm6, %ymm5, %ymm5    // ymm5 = {x[c0..c3]}

    vmulpd  (%r13), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r15
    jnz     .Lvec_loop

    // horizontal sum of ymm4 into xmm0
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm0

.Ltail_init:
    movq    %r14, %r15
    andq    $3, %r15                // remainder count
    jz      .Lstore

.Ltail_loop:
    movq    (%r12), %rax
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  (%r13), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %r12
    addq    $8, %r13
    decq    %r15
    jnz     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%r10,%rbx,8)    // y[i] = acc
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
