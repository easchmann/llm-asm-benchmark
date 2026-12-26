/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Strategy: each full time step is done as two "half-steps", each of which
 * reads from src and writes to dst; after every half-step the two pointers are
 * swapped.  So the first half-step reads A/writes B, the second reads B/writes
 * A, etc., and after 2*tsteps half-steps the pointers are back to their
 * original roles.
 *
 * Vectorized: 4 interior elements at a time (AVX, 256-bit, unaligned),
 *   dst[i..i+3] = (src[i-1..i+2] + src[i..i+3] + src[i+1..i+4]) / 3.0
 * which is exactly the same add order as the scalar code, so the results are
 * bit-identical to the reference loop.  Tail handled by scalar code.
 *
 * Only caller-saved registers are used; the stack and all callee-saved
 * registers are left untouched (no calls at all).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        test    %rdi, %rdi                 /* tsteps <= 0: nothing to do     */
        jle     .Lleave

        lea     (%rdi,%rdi), %rdi          /* half-steps = 2 * tsteps        */
        lea     -1(%rsi), %r9              /* r9 = n - 1  (end of interior)  */
        lea     -2(%rsi), %r8              /* r8 = n - 2  (# interior elems) */
        and     $-4, %r8                   /* round down to multiple of 4    */
        inc     %r8                        /* r8 = 1 + ((n-2) & -4)          */
        vbroadcastsd .LC0(%rip), %ymm2     /* 3.0 in all four lanes          */

        .p2align 4
.Lhalf:
        mov     $1, %eax                   /* i = 1                          */

        .p2align 4
.Lvec:                                      /* vectorized interior part       */
        cmp     %r8, %rax                  /* i < 1 + ((n-2) & -4) ?         */
        jge     .Lvecdone
        vmovupd -8(%rdx,%rax,8), %ymm0     /* src[i-1 .. i+2]                 */
        vmovupd   (%rdx,%rax,8), %ymm1     /* src[i   .. i+3]                 */
        vmovupd  8(%rdx,%rax,8), %ymm3     /* src[i+1 .. i+4]                 */
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm3, %ymm0, %ymm0
        vdivpd   %ymm2, %ymm0, %ymm0       /* / 3.0                           */
        vmovupd  %ymm0, (%rcx,%rax,8)      /* dst[i .. i+3]                   */
        add     $4, %rax
        jmp     .Lvec

.Lvecdone:                                  /* scalar tail for the rest        */
        .p2align 4
.Lscalar:
        cmp     %r9, %rax                  /* i < n - 1 ?                     */
        jge     .Lscaldone
        vmovsd  -8(%rdx,%rax,8), %xmm0     /* src[i-1]                        */
        vaddsd   (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0        /* / 3.0                           */
        vmovsd  %xmm0, (%rcx,%rax,8)       /* dst[i]                          */
        inc     %rax
        jmp     .Lscalar

.Lscaldone:                                 /* swap source and destination     */
        mov     %rdx, %r10
        mov     %rcx, %rdx
        mov     %r10, %rcx
        dec     %rdi                       /* another half-step done          */
        jnz     .Lhalf

.Lleave:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d


        .section .rodata
        .align  8
.LC0:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
