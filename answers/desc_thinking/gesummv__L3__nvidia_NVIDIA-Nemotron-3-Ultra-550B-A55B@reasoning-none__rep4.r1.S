/*
 * gesummv.S
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Computes  y = alpha * A * x + beta * B * x
 * tmp[] is used as a scratch buffer for alpha * A * x.
 */

.section .text
.globl gesummv
.type gesummv, @function
gesummv:

/* ------------------------------------------------------------------ */
/* Register map (System V AMD64 ABI)                                  */
/* ------------------------------------------------------------------ */
/* rdi = n                    (signed long)                           */
/* xmm0 = alpha                                                            */
/* xmm1 = beta                                                             */
/* rcx = A  (const double *)                                             */
/* r8  = B  (const double *)                                             */
/* r9  = tmp (double *)                                                  */
/* [rsp+8] = x  (const double *)                                         */
/* [rsp+16] = y (double *)                                               */

        /* ------------------------------------------------------------------ */
        /* Save callee-saved registers and arguments we need later            */
        /* ------------------------------------------------------------------ */
        pushq   %rbp
        movq    %rsp, %rbp

        pushq   %rbx                /* will hold n                        */
        pushq   %r12                /* will hold A                        */
        pushq   %r13                /* will hold B                        */
        pushq   %r14                /* will hold tmp                      */
        pushq   %r15                /* will hold y                        */

        movq    %rdi, %rbx          /* n    */
        movq    %rcx, %r12          /* A    */
        movq    %r8,  %r13          /* B    */
        movq    %r9,  %r14          /* tmp  */
        movq    16(%rbp), %r15      /* y    (8(%rbp) is return address)   */
        movq    24(%rbp), %rsi      /* x    (load 3rd stack arg into rsi) */

        /* xmm0 = alpha, xmm1 = beta already in the right registers       */

        /* ------------------------------------------------------------------ */
        /* First pass:  tmp = alpha * (A * x)                                */
        /* ------------------------------------------------------------------ */
        call    matvec_mul          /* tmp = A * x  (uses r12,rsi,rbx,r14)  */

        /* Scale tmp by alpha (tmp[i] *= alpha)                              */
        vbroadcastsd %xmm0, %ymm0   /* ymm0 = [alpha,alpha,alpha,alpha]     */
        testq   %rbx, %rbx
        jle     2f
        pxor    %xmm1, %xmm1        /* clear index */
1:
        vmovupd (%r14), %ymm2       /* load 4 tmp elements */
        vmulpd  %ymm0, %ymm2, %ymm2 /* * alpha */
        vmovupd %ymm2, (%r14)       /* store back */
        addq    $32, %r14           /* advance 4 doubles = 32 bytes */
        subq    $4, %rbx
        jg      1b
2:
        /* handle remainder (n % 4) */
        movq    %rbx, %rcx          /* rcx = remainder (0..3) neg or zero */
        negq    %rcx
        jz      after_scale
        /* rcx = 1,2,3 */
        leaq    -32(%r14), %r14     /* back up to last full chunk */
        /* we'll process 1..3 elements with scalar */
        testb   $1, %cl
        jz      3f
        vmovsd  (%r14), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14)
        addq    $8, %r14
3:
        testb   $2, %cl
        jz      after_scale
        vmovsd  (%r14), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14)
        addq    $8, %r14
after_scale:

        /* ------------------------------------------------------------------ */
        /* Second pass:  y = beta * (B * x)  +  tmp                           */
        /* ------------------------------------------------------------------ */
        /* Restore n into rbx */
        movq    %rdi, %rbx

        /* Compute B*x directly into y, scaled by beta, then add tmp */
        vbroadcastsd %xmm1, %ymm1   /* ymm1 = [beta,beta,beta,beta] */

        /* We'll iterate i=0..n-1 */
        xorl    %eax, %eax          /* row index i = 0 */
        testq   %rbx, %rbx
        jle     done

row_loop:
        /* pointer to B[i,*] */
        leaq    (%r13,%rax,8), %rdi /* rdi = &B[i*lda] but lda = n = rbx, so &B[i*n] */
        /* Actually lda = n, so B[i*n + j] */
        imulq   %rbx, %rax, %rdx    /* rdx = i * n */
        leaq    (%r13,%rdx,8), %rdi /* rdi = &B[i*n] */

        /* dot product of row i of B with x */
        xorpd   %xmm2, %xmm2        /* accumulator = 0 */
        xorl    %ecx, %ecx          /* j = 0 */
        cmpq    $4, %rbx
        jl      dot_scalar

dot_vec:
        vmovupd (%rdi,%rcx,8), %ymm3    /* B row */
        vmovupd (%rsi,%rcx,8), %ymm4    /* x */
        vmulpd  %ymm4, %ymm3, %ymm3
        vhaddpd %ymm3, %ymm3, %ymm3     /* hadd adjacent pairs */
        vhaddpd %ymm3, %ymm3, %ymm3     /* hadd again -> two sums in each 128-bit lane */
        vextractf128 $1, %ymm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     /* add high lane to low lane */
        vaddsd  %xmm3, %xmm2, %xmm2     /* accumulate */
        addq    $4, %rcx
        cmpq    %rbx, %rcx
        jl      dot_vec

dot_scalar:
        cmpq    %rbx, %rcx
        jge     dot_done
1:
        vmovsd  (%rdi,%rcx,8), %xmm3
        vmovsd  (%rsi,%rcx,8), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      1b

dot_done:
        /* scale by beta */
        vmulsd  %xmm1, %xmm2, %xmm2
        /* add tmp[i] */
        vaddsd  (%r14,%rax,8), %xmm2, %xmm2
        /* store to y[i] */
        vmovsd  %xmm2, (%r15,%rax,8)

        incq    %rax
        cmpq    %rbx, %rax
        jl      row_loop

done:
        /* ------------------------------------------------------------------ */
        /* Epilogue                                                            */
        /* ------------------------------------------------------------------ */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ------------------------------------------------------------------------ */
/* matvec_mul:  tmp = A * x                                                  */
/* Input:  r12 = A, rsi = x, rbx = n, r14 = tmp                             */
/* Clobbers: rax, rcx, rdx, rdi, ymm0-ymm5                                  */
/* ------------------------------------------------------------------------ */
.type matvec_mul, @function
matvec_mul:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %r12, %r13          /* A */
        movq    %rsi, %r12          /* x */
        movq    %rbx, %r14          /* n */
        movq    %r14, %r15          /* tmp (rename) */

        xorl    %eax, %eax          /* row i = 0 */
        testq   %r14, %r14
        jle     matvec_done

matvec_row_loop:
        /* rdi = &A[i*n] */
        imulq   %r14, %rax, %rdx    /* rdx = i * n */
        leaq    (%r13,%rdx,8), %rdi

        xorpd   %xmm0, %xmm0        /* accumulator */
        xorl    %ecx, %ecx          /* j = 0 */
        cmpq    $4, %r14
        jl      matvec_scalar

matvec_vec:
        vmovupd (%rdi,%rcx,8), %ymm1    /* A row chunk */
        vmovupd (%r12,%rcx,8), %ymm2    /* x chunk */
        vmulpd  %ymm2, %ymm1, %ymm1
        vhaddpd %ymm1, %ymm1, %ymm1
        vhaddpd %ymm1, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $4, %rcx
        cmpq    %r14, %rcx
        jl      matvec_vec

matvec_scalar:
        cmpq    %r14, %rcx
        jge     matvec_store
1:
        vmovsd  (%rdi,%rcx,8), %xmm1
        vmovsd  (%r12,%rcx,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        cmpq    %r14, %rcx
        jl      1b

matvec_store:
        vmovsd  %xmm0, (%r15,%rax,8)
        incq    %rax
        cmpq    %r14, %rax
        jl      matvec_row_loop

matvec_done:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

.size gesummv, .-gesummv
.size matvec_mul, .-matvec_mul
