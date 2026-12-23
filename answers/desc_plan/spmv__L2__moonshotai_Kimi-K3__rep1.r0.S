/* spmv: y = M x, CSR sparse matrix M (x86-64, System V AMD64, AVX2)
 *
 * Arguments:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     y = 7th arg on stack ([rsp+8] at entry)
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %r13
    pushq   %r15
    movq    32(%rsp), %r15          /* y (7th argument) */

    xorl    %ebx, %ebx              /* rbx = i = 0 */
    movq    (%rdx), %r13            /* r13 = start = rowptr[0] (nrows >= 1) */

.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    movq    8(%rdx,%rbx,8), %r11    /* r11 = end = rowptr[i+1] */
    movq    %r11, %rsi
    subq    %r13, %rsi              /* rsi = len = end - start (>= 0) */
    movq    %r13, %r10              /* r10 = j = start */
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator = 0.0 */

    /* vector inner loop: 4 nonzeros per iteration, while len >= 4 */
.Lvec_loop:
    cmpq    $4, %rsi
    jb      .Lreduce
    vmovdqu (%rcx,%r10,8), %ymm1    /* col[j..j+3] (64-bit indices) */
    vpcmpeqd %ymm2, %ymm2, %ymm2    /* all-ones mask (gather zeroes it) */
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2  /* x[col[j..j+3]] */
    vmovupd (%r8,%r10,8), %ymm4     /* val[j..j+3] */
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    subq    $4, %rsi
    jmp     .Lvec_loop

    /* horizontal reduction of ymm0 to a scalar (must precede the tail:
     * VEX scalar ops zero ymm[255:128], which would kill lanes 2-3) */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = (a2, a3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = (a0+a2, a1+a3) */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1.lo = a1+a3 */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0.lo = a0+a1+a2+a3 */

    /* scalar tail: len % 4 elements (or whole row if len < 4) */
.Ltail_loop:
    testq   %rsi, %rsi
    je      .Lstore
    movq    (%rcx,%r10,8), %rax     /* rax = col[j] */
    vmovsd  (%r8,%r10,8), %xmm4     /* xmm4 = val[j] */
    vmulsd  (%r9,%rax,8), %xmm4, %xmm4  /* val[j] * x[col[j]] */
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r10
    decq    %rsi
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%r15,%rbx,8)    /* y[i] = row dot product */
    movq    %r11, %r13              /* next row's start = this row's end */
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r13
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
