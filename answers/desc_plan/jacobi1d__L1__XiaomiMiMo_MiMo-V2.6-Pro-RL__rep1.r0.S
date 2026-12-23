/*
 * jacobi1d  --  x86-64 (AVX/AVX2) implementation
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Semantics (per time step):
 *   for i = 1 .. n-2 : B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i = 1 .. n-2 : A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Both sweeps have exactly the same shape ("dst[i] = (src[i-1] + src[i] +
 * src[i+1]) / 3"), so the code below runs 2*tsteps identical sweeps with the
 * roles of A and B simply swapped between them.
 *
 * Floating point: the adds are done strictly left-to-right
 * ((x0 + x1) + x2) and the division is a true IEEE division by 3.0
 * (not a multiply by 1/3), so results match a naive C reference bit for bit.
 * MXCSR is never modified.
 *
 * Only elements 1 .. n-2 are written; reads stay inside 0 .. n-1.
 * Unaligned accesses are used throughout (bases are only 8-byte guaranteed
 * to be 8-byte aligned).  A and B are assumed not to overlap.
 *
 * Registers used: rdi, rsi, rdx, rcx, r8, r9, r10, r11, rax and
 * xmm/ymm 0-2, 15.  No callee-saved registers are touched and no call is
 * made, hence there is no prologue/epilogue besides vzeroupper + ret.
 */

        .text

/*
 * Macro: one full sweep.
 *   src = %rdx, dst = %rcx, n = %rsi
 *   Updates dst[1 .. n-2] from src[0 .. n-1], then leaves src/dst alone.
 * Uses %r8  = walk pointer p0 = &src[i-1]
 *      %r11 = dst - src   (so the store address is 8(%r8, %r11))
 *      %rax = number of 4-wide vector chunks, %r10 = remaining scalar count
 * Local numeric labels 1..4 are reused by the other instantiations, which is
 * exactly what numeric local labels are designed for.
 */
        .macro  jsweep
        mov     %rsi, %r9               /* r9  = count = n-2            */
        sub     $2, %r9
        mov     %r9, %rax
        shr     $2, %rax                /* rax = vecCount = (n-2) >> 2  */
        mov     %r9, %r10
        and     $3, %r10                /* r10 = tailCount = (n-2) & 3  */
        mov     %rdx, %r8               /* p0 = &src[0] = &src[i-1],i=1 */
        mov     %rcx, %r11
        sub     %rdx, %r11              /* r11 = dst - src              */

        test    %rax, %rax
        jz      2f
        .p2align 4
1:      /* vector loop: i = 1 + 4k, k = 0 .. vecCount-1                  */
        vmovupd (%r8), %ymm0            /* src[i-1 .. i+2]               */
        vmovupd 8(%r8), %ymm1           /* src[i   .. i+3]               */
        vmovupd 16(%r8), %ymm2          /* src[i+1 .. i+4]               */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (src[i-1] + src[i])           */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + src[i+1]                    */
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0                         */
        vmovupd %ymm0, 8(%r8,%r11,1)    /* dst[i .. i+3]                 */
        add     $32, %r8
        dec     %rax
        jnz     1b
2:
        test    %r10, %r10
        jz      4f
        .p2align 4
3:      /* scalar tail: at most 3 elements                                */
        movsd   (%r8), %xmm0            /* src[i-1]                      */
        movsd   8(%r8), %xmm1           /* src[i]                        */
        movsd   16(%r8), %xmm2          /* src[i+1]                      */
        addsd   %xmm1, %xmm0            /* (src[i-1] + src[i])           */
        addsd   %xmm2, %xmm0            /* + src[i+1]                    */
        divsd   %xmm15, %xmm0           /* / 3.0                         */
        movsd   %xmm0, 8(%r8,%r11,1)    /* dst[i]                        */
        add     $8, %r8
        dec     %r10
        jnz     3b
4:
        .endm

        .p2align 4,,15
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        test    %rdi, %rdi              /* nothing to do if tsteps <= 0  */
        jle     .Lexit

        vbroadcastsd .LC0(%rip), %ymm15 /* ymm15 = 3.0 in every lane     */
                                        /* (xmm15[0] = 3.0 as well)     */

        .p2align 4
.Ltstep:
        /* --- sweep 1: src = A (%rdx), dst = B (%rcx) --- */
        jsweep

        xchg    %rdx, %rcx              /* swap roles: src = B, dst = A  */

        /* --- sweep 2: src = B, dst = A --- */
        jsweep

        xchg    %rdx, %rcx              /* restore (%rdx,%rcx) = (A,B)   */

        dec     %rdi
        jnz     .Ltstep

.Lexit:
        vzeroupper                      /* avoid AVX<->SSE penalties     */
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .align  8
.LC0:
        .double 3.0

        .section        .note.GNU-stack,"",@progbits
