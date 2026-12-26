/*
 * gemm(ni, nj, nk, alpha, beta, C, A, B)
 *
 *   C: ni x nj  (row-major)   A: ni x nk   B: nk x nj
 *
 *   for (i = 0; i < ni; i++) {
 *       for (j = 0; j < nj; j++) C[i*nj + j] *= beta;
 *       for (k = 0; k < nk; k++)
 *           for (j = 0; j < nj; j++)
 *               C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j];
 *   }
 *
 * x86-64, System V ABI, GNU assembler (AT&T).  SSE2 / AVX / AVX2 only,
 * no FMA (keeps the reference's rounding exactly: (alpha*A[i,k])*B[k,j]).
 * No calls, no alignment assumptions, no reads outside the arrays.
 */

    .text
    .globl gemm
    .type gemm, @function
    .p2align 5
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* long-lived state */
    movq    %rsi, %rbx              /* rbx = nj                        */
    movq    %rdx, %r12              /* r12 = nk                        */
    movq    %r8,  %r13              /* r13 = pointer to A row          */
    movq    %rcx, %r14              /* r14 = pointer to C row          */
    movq    %r9,  %r15              /* r15 = B base                    */

    vmovapd %xmm0, %xmm15           /* xmm15 = alpha                   */
    vbroadcastsd %xmm1, %ymm13      /* ymm13 = [beta,beta,beta,beta]   */
                                    /* (xmm13 = [beta,beta] for tails) */

    .p2align 5
.Lrow:
    movq    %rbx, %r8
    shrq    $2, %r8                 /* r8 = nj >> 2 : 4-column blocks  */
    xorl    %ecx, %ecx              /* rcx = byte offset in the row    */
    testq   %r8, %r8
    jz      .Ltail                  /* nj < 4                          */

    .p2align 5
.Lpair:
    testq   %r8, %r8
    jz      .Ltail
    cmpq    $1, %r8
    je      .Lone                   /* exactly one 4-column block left */

    /* ---- 8 columns at a time (two 4-wide blocks) -------------------- */
    vmovupd (%r14,%rcx),    %ymm0   /* acc0 = beta * C[i, 4b .. 4b+3]  */
    vmovupd 32(%r14,%rcx),  %ymm3   /* acc1 = beta * C[i, 4b+4 .. +7]  */
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm3, %ymm3

    movq    %r13, %r10              /* -> A[i,k]                       */
    movq    %r15, %rax              /* -> B[k,0]                       */
    movq    %r12, %rdx              /* k counter = nk                  */

    .p2align 5
.Lkp:
    vmulsd  (%r10), %xmm15, %xmm5   /* t = alpha * A[i,k]              */
    vbroadcastsd %xmm5, %ymm1
    vmovupd (%rax,%rcx),   %ymm2    /* B[k, 4b .. 4b+3]                */
    vmovupd 32(%rax,%rcx), %ymm4    /* B[k, 4b+4 .. 4b+7]              */
    vmulpd  %ymm1, %ymm2, %ymm2     /* t * B[k,j]                      */
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm0, %ymm0     /* acc0 += ...                     */
    vaddpd  %ymm4, %ymm3, %ymm3     /* acc1 += ...                     */
    addq    $8, %r10
    leaq    (%rax,%rbx,8), %rax     /* rax += nj*8  (next row of B)    */
    decq    %rdx
    jnz     .Lkp

    vmovupd %ymm0, (%r14,%rcx)
    vmovupd %ymm3, 32(%r14,%rcx)
    addq    $64, %rcx
    subq    $2, %r8
    jmp     .Lpair

    /* ---- single 4-column block ------------------------------------- */
.Lone:
    vmovupd (%r14,%rcx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0    /* C *= beta                       */

    movq    %r13, %r10
    movq    %r15, %rax
    movq    %r12, %rdx

    .p2align 5
.Lk4:
    vmulsd  (%r10), %xmm15, %xmm5   /* t = alpha * A[i,k]              */
    vbroadcastsd %xmm5, %ymm1
    vmovupd (%rax,%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %r10
    leaq    (%rax,%rbx,8), %rax
    decq    %rdx
    jnz     .Lk4

    vmovupd %ymm0, (%r14,%rcx)
    addq    $32, %rcx

    /* ---- tail columns: rcx = 8*(nj & ~3) here ---------------------- */
.Ltail:
    testb   $2, %bl                 /* nj & 2 : two columns left?      */
    jz      .Ltail1

    vmovupd (%r14,%rcx), %xmm0
    vmulpd  %xmm13, %xmm0, %xmm0    /* xmm13 = [beta,beta]             */

    movq    %r13, %r10
    movq    %r15, %rax
    movq    %r12, %rdx

    .p2align 5
.Lk2:
    vmulsd  (%r10), %xmm15, %xmm5
    vbroadcastsd %xmm5, %ymm1
    vmovupd (%rax,%rcx), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    leaq    (%rax,%rbx,8), %rax
    decq    %rdx
    jnz     .Lk2

    vmovupd %xmm0, (%r14,%rcx)
    addq    $16, %rcx

.Ltail1:
    testb   $1, %bl                 /* nj & 1 : one column left?       */
    jz      .Lnextrow

    vmovsd  (%r14,%rcx), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0    /* lane 0 of ymm13 is beta         */

    movq    %r13, %r10
    movq    %r15, %rax
    movq    %r12, %rdx

    .p2align 5
.Lk1:
    vmulsd  (%r10), %xmm15, %xmm5   /* t = alpha * A[i,k]              */
    vmulsd  (%rax,%rcx), %xmm5, %xmm5 /* t * B[k, nj-1]                */
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %r10
    leaq    (%rax,%rbx,8), %rax
    decq    %rdx
    jnz     .Lk1

    vmovsd  %xmm0, (%r14,%rcx)

    /* ---- next row of A and C -------------------------------------- */
.Lnextrow:
    leaq    (%r13,%r12,8), %r13     /* A row += nk*8                   */
    leaq    (%r14,%rbx,8), %r14     /* C row += nj*8                   */
    decq    %rdi                    /* i countdown = ni                */
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
