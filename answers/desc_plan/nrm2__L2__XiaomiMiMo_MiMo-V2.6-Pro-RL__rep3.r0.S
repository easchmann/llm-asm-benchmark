/* nrm2: Euclidean norm  sqrt(sum_i x[i]^2)  — x86-64 AT&T, SysV ABI
 *
 *   double nrm2(long n, const double *x);
 *
 *   RDI = n (>= 1), RSI = x -> returns double in XMM0.
 *   Uses AVX (no AVX2/AVX-512, no external calls, no stack use).
 */
        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2,@function
nrm2:
        /* --- split n into: 16-double chunk count, leftover 4-double blocks,
               leftover scalars -------------------------------------------- */
        movq    %rdi, %rcx
        shrq    $2, %rcx            /* rcx = n >> 2  (4-double blocks)       */
        movq    %rcx, %r8
        shrq    $2, %r8             /* r8  = (n >> 2) >> 2  (16-double chunks)*/
        andl    $3, %ecx            /* rcx = leftover 4-double blocks (0..3)  */
        andl    $3, %edi            /* rdi = scalar tail count n & 3 (0..3)   */
        movq    %rsi, %rax          /* rax = walking pointer p = x            */

        /* --- zero the four vector accumulators and the scalar accumulator --- */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm6, %xmm6, %xmm6

        testq   %r8, %r8
        je      .Lblocks

        /* --- main loop: 16 doubles (4 ymm blocks) per iteration ----------- */
        .p2align 4
.Lchunk:
        vmovupd (%rax),      %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd 32(%rax),    %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 64(%rax),    %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd 96(%rax),    %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $128, %rax
        decq    %r8
        jne     .Lchunk

        /* --- leftover complete 4-double blocks --------------------------- */
.Lblocks:
        testq   %rcx, %rcx
        je      .Ltail
.Lblock:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        addq    $32, %rax
        decq    %rcx
        jne     .Lblock

        /* --- leftover scalars (n & 3 elements) --------------------------- */
.Ltail:
        testq   %rdi, %rdi
        je      .Lreduce
.Lscalar:
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        addq    $8, %rax
        decq    %rdi
        jne     .Lscalar

        /* --- horizontal reduction --------------------------------------- */
.Lreduce:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1      /* ymm1 = [a0,a1,a2,a3]           */
        vextractf128 $1, %ymm1, %xmm2     /* xmm2 = [a2,a3]                 */
        vaddpd  %xmm2, %xmm1, %xmm1       /* xmm1 = [a0+a2, a1+a3]          */
        vunpckhpd %xmm1, %xmm1, %xmm0     /* xmm0 = [a1+a3, a1+a3]          */
        vaddsd  %xmm0, %xmm1, %xmm0       /* xmm0 = a0+a1+a2+a3             */
        vaddsd  %xmm6, %xmm0, %xmm0       /* + scalar tail sum              */
        vsqrtsd %xmm0, %xmm0, %xmm0       /* ||x||_2                        */
        vzeroupper
        ret
        .size   nrm2,.-nrm2

        .section .note.GNU-stack,"",@progbits
