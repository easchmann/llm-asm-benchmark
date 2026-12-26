/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 calling convention:
 *   rdi = n   (long, n >= 1)
 *   xmm0 = a  (double)
 *   rdx  = x  (double *)
 *
 * Computes x[i] <- a * x[i] for i = 0 .. n-1 (in place).
 * Uses SSE2/AVX only (no AVX-512), calls nothing.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* broadcast a */
        vbroadcastsd    %xmm0, %ymm1            /* ymm1 = [a,a,a,a]   */
        vmovddup        %xmm0, %xmm3            /* xmm3 = [a,a]       */

        movq            %rdi, %rcx
        andq            $7, %rcx                /* rcx = n & 7 (tail) */
        movq            %rdi, %rax
        shrq            $3, %rax                /* rax = n / 8        */
        jz              .Ltail4

        /* main loop: 8 doubles (64 bytes) per iteration */
        .p2align 4
.Lloop8:
        vmovupd         (%rdx), %ymm2
        vmovupd         32(%rdx), %ymm4
        vmulpd          %ymm1, %ymm2, %ymm2
        vmulpd          %ymm1, %ymm4, %ymm4
        vmovupd         %ymm2, (%rdx)
        vmovupd         %ymm4, 32(%rdx)
        addq            $64, %rdx
        decq            %rax
        jnz             .Lloop8

        /* tail: at most one 4-wide chunk, one 2-wide chunk, one scalar */
.Ltail4:
        testq           $4, %rcx
        jz              .Ltail2
        vmovupd         (%rdx), %ymm2
        vmulpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdx)
        addq            $32, %rdx

.Ltail2:
        testq           $2, %rcx
        jz              .Ltail1
        vmovupd         (%rdx), %xmm2
        vmulpd          %xmm3, %xmm2, %xmm2
        vmovupd         %xmm2, (%rdx)
        addq            $16, %rdx

.Ltail1:
        testq           $1, %rcx
        jz              .Ldone
        vmovsd          (%rdx), %xmm2
        vmulsd          %xmm0, %xmm2, %xmm2
        vmovsd          %xmm2, (%rdx)

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
