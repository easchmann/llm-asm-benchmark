/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI (Linux):
 *      rdi  = n       (long, n >= 1)
 *      xmm0 = a       (double)
 *      rdx  = x       (double *)
 *
 * Computes the in-place scaling  x[i] <- a * x[i],  i = 0 .. n-1.
 *
 * Notes:
 *  - Only baseline SSE2 instructions are used (no VEX/AVX), so the code
 *    can run on any x86-64 CPU / emulator.
 *  - Unaligned loads/stores (movupd/movsd) are used, so x needs no
 *    particular alignment.
 *  - Every memory access stays strictly inside [x, x + n*8).
 *  - No calls and no use of callee-saved registers.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        unpcklpd        %xmm0, %xmm0            /* xmm0 = [a, a] */

        movq            %rdi, %rcx              /* rcx = n          */
        testq           %rcx, %rcx
        jle             .Ldone                  /* n <= 0: nothing to do */

        movq            %rcx, %rax
        shrq            $3, %rax                /* rax = n / 8 (8-elem blocks) */
        andq            $7, %rcx                /* rcx = n % 8 (leftovers)     */

        testq           %rax, %rax
        jz              .Ltail4

        /* main loop: 8 doubles (64 bytes) per iteration */
        .p2align 4
.Lloop8:
        movupd          (%rdx), %xmm1
        movupd          16(%rdx), %xmm2
        movupd          32(%rdx), %xmm3
        movupd          48(%rdx), %xmm4
        mulpd           %xmm0, %xmm1
        mulpd           %xmm0, %xmm2
        mulpd           %xmm0, %xmm3
        mulpd           %xmm0, %xmm4
        movupd          %xmm1, (%rdx)
        movupd          %xmm2, 16(%rdx)
        movupd          %xmm3, 32(%rdx)
        movupd          %xmm4, 48(%rdx)
        addq            $64, %rdx
        decq            %rax
        jnz             .Lloop8

        /* leftovers: at most 4 + 2 + 1 elements */
.Ltail4:
        testq           $4, %rcx
        jz              .Ltail2
        movupd          (%rdx), %xmm1
        movupd          16(%rdx), %xmm2
        mulpd           %xmm0, %xmm1
        mulpd           %xmm0, %xmm2
        movupd          %xmm1, (%rdx)
        movupd          %xmm2, 16(%rdx)
        addq            $32, %rdx

.Ltail2:
        testq           $2, %rcx
        jz              .Ltail1
        movupd          (%rdx), %xmm1
        mulpd           %xmm0, %xmm1
        movupd          %xmm1, (%rdx)
        addq            $16, %rdx

.Ltail1:
        testq           $1, %rcx
        jz              .Ldone
        movsd           (%rdx), %xmm1
        mulsd           %xmm0, %xmm1            /* xmm0.low = a */
        movsd           %xmm1, (%rdx)

.Ldone:
        ret
        .size           scal, .-scal

        .section .note.GNU-stack,"",@progbits
