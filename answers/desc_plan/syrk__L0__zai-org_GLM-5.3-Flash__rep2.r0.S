/* syrk: C = beta*C + alpha * A*A^T, lower triangle only (j <= i)        */
/* void syrk(long n, long m, double alpha, double beta, double *C,      */
/*           const double *A)                                           */
/* System V AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx    */
/* AVX (256-bit), no AVX-512, no calls.                                 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* rbx = n                        */
    movq    %rsi, %r12              /* r12 = m                        */
    movq    %rcx, %r13              /* r13 = A base                   */
    movq    %rdx, %r14              /* r14 = C base                   */
    vmovapd %xmm0, %xmm15           /* xmm15 = alpha                  */
    vmovapd %xmm1, %xmm13           /* xmm13 = beta                   */
    vbroadcastsd %xmm13, %ymm12     /* ymm12 = beta broadcast         */

    movq    %rbx, %r10
    shlq    $3, %r10                /* r10 = n*8  (C row stride)      */
    movq    %r12, %r11
    shlq    $3, %r11                /* r11 = m*8  (A row stride)      */

    movq    %r13, %r8               /* r8  = A row i pointer          */
    movq    %r14, %r9               /* r9  = C row i pointer          */
    xorl    %r15d, %r15d            /* r15 = i = 0                    */

.Li_loop:
    cmpq    %rbx, %r15
    jge     .Ldone
    leaq    1(%r15), %rsi           /* rsi = L = i+1 (elements in row)*/

    /* ---- beta scaling of C row i, elements 0 .. L-1 ----            */
    xorl    %eax, %eax              /* byte offset                    */
    movq    %rsi, %rcx
    shlq    $3, %rcx
    andq    $-32, %rcx              /* full bytes (L & ~3)*8          */
.Lbeta_vec:
    cmpq    %rcx, %rax
    jae     .Lbeta_tail
    vmovupd (%r9,%rax), %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)
    addq    $32, %rax
    jmp     .Lbeta_vec
.Lbeta_tail:
    movq    %rsi, %rdx
    andq    $3, %rdx                /* r = L & 3                      */
    cmpq    $2, %rdx
    jl      .Lbeta_1
    vmovddup %xmm13, %xmm0           /* beta in both lanes             */
    vmovupd (%r9,%rax), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%r9,%rax)
    addq    $16, %rax
    subq    $2, %rdx
.Lbeta_1:
    testq   %rdx, %rdx
    jz      .Lj_init
    vmovsd  (%r9,%rax), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax)

    /* ---- dot products for j = 0 .. L-1 ----                         */
.Lj_init:
    movq    %r13, %rbp              /* rbp = row j of A (starts row 0)*/
    movq    %r9, %rdx               /* rdx = &C[i*n+j]                */
    xorl    %edi, %edi              /* rdi = j = 0                    */
.Lj_loop:
    cmpq    %rsi, %rdi
    jge     .Lnext_i

    vxorpd  %ymm2, %ymm2, %ymm2     /* main accumulator chain 1       */
    vxorpd  %ymm3, %ymm3, %ymm3     /* main accumulator chain 2       */
    vxorpd  %xmm5, %xmm5, %xmm5     /* 2-wide tail accumulator        */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar tail accumulator        */

    /* k loop: full 4-wide chunks, two independent accumulators        */
    xorl    %eax, %eax
    movq    %r12, %rcx
    shlq    $3, %rcx
    andq    $-32, %rcx              /* rcx = full bytes = (m&~3)*8    */
    pushq   %rdx                    /* save C element pointer         */
    leaq    -64(%rcx), %rdx         /* 2-chunk limit (signed cmp ok)  */
.Lk_vec2:
    cmpq    %rdx, %rax
    jg      .Lk_vec1
    vmovupd (%r8,%rax), %ymm0
    vmovupd (%rbp,%rax), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 32(%r8,%rax), %ymm0
    vmovupd 32(%rbp,%rax), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $64, %rax
    jmp     .Lk_vec2
.Lk_vec1:
    cmpq    %rcx, %rax
    jae     .Lk_end
    vmovupd (%r8,%rax), %ymm0
    vmovupd (%rbp,%rax), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    jmp     .Lk_vec1
.Lk_end:
    popq    %rdx

    /* 2-wide tail (m & 3 elements)                                    */
    movq    %r12, %rcx
    andq    $3, %rcx
.Lk_pair:
    cmpq    $2, %rcx
    jl      .Lk_1
    vmovupd (%r8,%rax), %xmm0
    vmovupd (%rbp,%rax), %xmm1
    vmulpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    addq    $16, %rax
    subq    $2, %rcx
    jmp     .Lk_pair
.Lk_1:
    testq   %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%r8,%rax), %xmm0
    vmulsd  (%rbp,%rax), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    /* horizontal reduction: ymm2 = sum over k                         */
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* lane0 = total of 4 lanes       */
    vhaddpd %xmm5, %xmm5, %xmm5     /* lane0 = sum of 2-wide tail     */
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2    /* alpha * d                      */

    /* C[i*n+j] = C[i*n+j] + alpha*d  (beta already applied)           */
    vmovsd  (%rdx), %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx

    incq    %rdi
    addq    %r11, %rbp              /* next row j of A                */
    jmp     .Lj_loop

.Lnext_i:
    addq    %r11, %r8               /* advance A row i pointer        */
    addq    %r10, %r9               /* advance C row i pointer        */
    incq    %r15
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk
