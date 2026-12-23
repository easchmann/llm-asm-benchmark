/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per timestep, twice (first into B from A, then into A from B):
 *     D[i] = (S[i-1] + S[i] + S[i+1]) * (1/3),   i = 1 .. n-2
 * Elements 0 and n-1 of both arrays are never written (fixed boundaries).
 *
 * AVX/AVX2, no FMA (so the rounding sequence is exactly ((a+b)+c)),
 * no stack use, no callee-saved registers, no calls.
 */

        .file    "jacobi1d.S"

        .section .rodata
        .align   8
.Lone_third:
        .quad    0x3FD5555555555555          /* bit pattern of the double 1/3 */

        .text
        .p2align 4
        .globl   jacobi1d
        .type    jacobi1d, @function
jacobi1d:
        /* guard: tsteps <= 0 -> nothing to do */
        testq    %rdi, %rdi
        jle      .Lreturn

        /* rsi = L = 8*(n-1): byte offset of the boundary element n-1 */
        decq     %rsi
        shlq     $3, %rsi

        /* r9 = V = L-32 = 8*n-40 : last byte offset at which a 4-wide
           vector may start (V can be negative for small n: fine, signed) */
        leaq     -32(%rsi), %r9

        /* rdi = 2*tsteps : sweep counter (one sweep per half-step) */
        leaq     (%rdi,%rdi), %rdi

        /* ymm3 = 1/3 in all 4 lanes (xmm3 lanes are also 1/3) */
        vbroadcastsd .Lone_third(%rip), %ymm3

.Lsweep:
        movq     $8, %r8                     /* O = 8*i, i starts at 1 */
        cmpq     %r9, %r8                    /* need O <= V for a vector block */
        jg       .Ltail

        .p2align 4
.Lvec:
        vmovupd  -8(%rdx,%r8), %ymm0         /* S[i-1 .. i+2] */
        vmovupd    (%rdx,%r8), %ymm1         /* S[i   .. i+3] */
        vmovupd   8(%rdx,%r8), %ymm2         /* S[i+1 .. i+4] */
        vaddpd   %ymm1, %ymm0, %ymm0         /* (S[i-1]+S[i]) */
        vaddpd   %ymm2, %ymm0, %ymm0         /* + S[i+1]      */
        vmulpd   %ymm3, %ymm0, %ymm0         /* *(1/3)        */
        vmovupd  %ymm0, (%rcx,%r8)           /* D[i .. i+3]   */
        addq     $32, %r8                    /* 4 elements per step */
        cmpq     %r9, %r8
        jle      .Lvec

        /* scalar tail: (n-2) mod 4 elements, one at a time */
.Ltail:
        cmpq     %rsi, %r8                   /* while O < L */
        jge      .Lnext
.Lscalar:
        vmovsd   -8(%rdx,%r8), %xmm0         /* S[i-1] */
        vaddsd    (%rdx,%r8), %xmm0, %xmm0   /* + S[i]  */
        vaddsd   8(%rdx,%r8), %xmm0, %xmm0   /* + S[i+1]*/
        vmulsd   %xmm3, %xmm0, %xmm0         /* *(1/3)  */
        vmovsd   %xmm0, (%rcx,%r8)           /* D[i]    */
        addq     $8, %r8
        cmpq     %rsi, %r8
        jl       .Lscalar

.Lnext:
        xchgq    %rdx, %rcx                  /* source <-> destination */
        decq     %rdi
        jnz      .Lsweep

.Lreturn:
        vzeroupper
        ret

        .size    jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
