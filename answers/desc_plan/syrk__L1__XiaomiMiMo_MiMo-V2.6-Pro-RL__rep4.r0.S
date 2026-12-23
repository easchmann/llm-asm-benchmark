/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C is n x n, A is n x m, both row-major.  Only the lower triangle
 *  of C (including the diagonal) is updated:
 *
 *      for i in 0..n-1:
 *          for j in 0..i:
 *              dot     = sum_k A[i][k] * A[j][k]
 *              C[i][j] = beta * C[i][j] + alpha * dot
 *
 *  SysV AMD64:  n=%rdi  m=%rsi  alpha=%xmm0  beta=%xmm1  C=%rdx  A=%rcx
 *  GNU as, AT&T syntax.  Uses SSE2 / AVX / AVX2 only, no calls.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        /* ---- prologue: save callee-saved registers ---- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* alpha / beta live in caller-saved xmm regs; no calls are made */
        movapd  %xmm0, %xmm14               /* xmm14 = alpha */
        movapd  %xmm1, %xmm15               /* xmm15 = beta  */

        /* ---- loop-invariant constants ---- */
        movq    %rdi, %r12                  /* r12 = n                     */
        movq    %rsi, %r13
        shlq    $3, %r13                    /* r13 = 8*m   (A row stride,
                                               end of the k sweep)         */
        movq    %rdi, %r14
        shlq    $3, %r14                    /* r14 = 8*n   (C row stride)  */
        movq    %rsi, %r15
        andq    $-4, %r15
        shlq    $3, %r15                    /* r15 = 8*(m & ~3) = end of
                                               the packed (a multiple of 4)
                                               part of a row               */
        movq    %rsi, %rbx
        shrq    $3, %rbx
        shlq    $6, %rbx                    /* rbx = 64*(m >> 3) = end of
                                               the 8-element blocks        */

        /* rdx = A base, rcx = C base */
        movq    %rcx, %rax
        movq    %rdx, %rcx
        movq    %rax, %rdx

        xorl    %r10d, %r10d                /* i = 0                       */
        movq    %rdx, %rdi                  /* rdi = &A[i][0]              */
        movq    %rcx, %rax                  /* rax = &C[i][0]              */

        /* ---------------- i loop: i = 0 .. n-1 ---------------- */
        .p2align 4
.L_i:
        xorl    %r9d, %r9d                  /* j = 0                       */
        movq    %rdx, %rsi                  /* rsi = &A[j][0]              */
        movq    %rax, %r8                   /* r8  = &C[i][j]              */

        /* ---------------- j loop: j = 0 .. i ---------------- */
        .p2align 4
.L_j:
        /* -------- dot(A[i][*], A[j][*]) over k = 0 .. m-1 -------- */
        vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 = 0                    */
        vxorpd  %ymm1, %ymm1, %ymm1         /* acc1 = 0                    */
        vxorpd  %xmm10, %xmm10, %xmm10      /* tail accumulator = 0        */
        xorl    %r11d, %r11d                /* byte offset o = 0           */

        /* Phase A: 8 doubles per iteration, up to offset 64*(m>>3) */
        .p2align 4
.L_A_body:
        vmovupd (%rdi,%r11), %ymm2          /* A[i][k .. k+3]              */
        vmovupd (%rsi,%r11), %ymm3          /* A[j][k .. k+3]              */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0         /* acc0 += A_i*A_j             */
        vmovupd 32(%rdi,%r11), %ymm4        /* A[i][k+4 .. k+7]            */
        vmovupd 32(%rsi,%r11), %ymm5        /* A[j][k+4 .. k+7]            */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1         /* acc1 += A_i*A_j             */
        addq    $64, %r11
.L_A:
        cmpq    %rbx, %r11                  /* o < 64*(m>>3) ?             */
        jb      .L_A_body

        /* Phase B: one leftover 4-double block, if any */
        cmpq    %r15, %r11                  /* o < 8*(m & ~3) ?            */
        jae     .L_C
        vmovupd (%rdi,%r11), %ymm2
        vmovupd (%rsi,%r11), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r11

        /* Phase C: scalar tail, up to the end of the row (8*m) */
        .p2align 4
.L_C:
        cmpq    %r13, %r11                  /* o < 8*m ?                   */
        jae     .L_reduce
        vmovsd  (%rdi,%r11), %xmm12
        vmulsd  (%rsi,%r11), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm10, %xmm10
        addq    $8, %r11
        jmp     .L_C

        /* -------- horizontal reduction of the accumulators -------- */
.L_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0         /* acc0 += acc1                */
        vextractf128 $1, %ymm0, %xmm11      /* high 4 lanes                */
        vaddpd  %xmm0, %xmm11, %xmm11       /* [4]+[0], [5]+[1]            */
        vunpckhpd %xmm11, %xmm11, %xmm12    /* [5]+[1] duplicated          */
        vaddsd  %xmm12, %xmm11, %xmm11      /* total of the 8 lanes        */
        vaddsd  %xmm10, %xmm11, %xmm11      /* plus scalar tail -> dot     */

        /* -------- C[i][j] = beta*C[i][j] + alpha*dot -------- */
        vmovsd  (%r8), %xmm13
        vmulsd  %xmm15, %xmm13, %xmm13      /* beta * old                  */
        vmulsd  %xmm14, %xmm11, %xmm11      /* alpha * dot                 */
        vaddsd  %xmm11, %xmm13, %xmm13
        vmovsd  %xmm13, (%r8)

        /* -------- next column of row i -------- */
        addq    $8, %r8                     /* C[i][j] -> C[i][j+1]        */
        addq    %r13, %rsi                  /* A row j -> row j+1          */
        incq    %r9
        cmpq    %r10, %r9                   /* j <= i ?  (diagonal kept)   */
        jbe     .L_j

        /* -------- next row -------- */
        addq    %r13, %rdi                  /* A row i -> row i+1          */
        addq    %r14, %rax                  /* C row i -> row i+1          */
        incq    %r10
        cmpq    %r12, %r10                  /* i < n ?                     */
        jb      .L_i

        /* ---- epilogue ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
