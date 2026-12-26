/*
 *  void scal(long n, double a, double *x);
 *
 *      for (long i = 0; i < n; i++)
 *          x[i] = a * x[i];
 *
 *  System V AMD64 calling convention:
 *      n   -> %rdi
 *      a   -> %xmm0
 *      x   -> %rsi
 *
 *  Uses only SSE2/AVX/AVX2 (no AVX-512), no calls, no stack frame.
 *  Tail elements are handled with 128-bit and scalar ops so that any
 *  n >= 1 (in fact any n >= 0) works correctly, regardless of the
 *  alignment of x.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* Broadcast a over 4 doubles: ymm1 = [a a a a]  (AVX only) */
        vmovddup        %xmm0, %xmm1              /* xmm1 = [a a]           */
        vinsertf128     $1, %xmm1, %ymm1, %ymm1   /* ymm1 = [a a a a]       */

        movq            %rsi, %rdx               /* rdx = current pointer   */
        movq            %rdi, %rax
        shrq            $2, %rax                  /* rax = n / 4             */
        je              .Ltail

        movq            %rax, %r8                 /* block counter           */
        .p2align 4
.Lloop4:
        vmulpd          (%rdx), %ymm1, %ymm2      /* 4 doubles (unaligned ok)*/
        vmovupd         %ymm2, (%rdx)
        addq            $32, %rdx
        decq            %r8
        jne             .Lloop4

.Ltail:
        testb           $2, %dil                  /* n & 2: two doubles left */
        je              .Lodd
        vmulpd          (%rdx), %xmm1, %xmm2
        vmovupd         %xmm2, (%rdx)
        addq            $16, %rdx

.Lodd:
        testb           $1, %dil                  /* n & 1: one double left  */
        je              .Ldone
        vmulsd          (%rdx), %xmm0, %xmm2      /* xmm0[0] still holds a   */
        vmovsd          %xmm2, (%rdx)

.Ldone:
        vzeroupper                                 /* clean up AVX state      */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
