/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V ABI arguments:
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * The two passes of one time step ("B from A", "A from B") are handled as
 * generic half-steps: each half-step reads from (%rdx) and writes to (%rcx)
 * and afterwards the two pointers are swapped.  After 2*tsteps half-steps the
 * pointers are back at A and B.
 *
 * Register map (all caller-saved, no stack frame):
 *   %rdi = number of remaining half-steps (2 * tsteps)
 *   %rsi = n                 (unchanged)
 *   %rdx = source pointer    (%rcx = destination pointer)
 *   %r9  = n-1               (exclusive end of the interior)
 *   %r8  = 1 + ((n-2) & -4)  (end of the vectorized part / start of scalar part)
 *   %rax = index i
 *   %ymm2 = 3.0 broadcast over 4 lanes
 *
 * Everything reads src[i-1], src[i], src[i+1] and writes dst[i] for
 * 1 <= i <= n-2 only; the boundary elements 0 and n-1 are never written.
 */

        .section        .rodata
        .align  32
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        test    %rdi, %rdi               /* tsteps == 0: nothing to do      */
        jz      .Ldone

        lea     -1(%rsi), %r9            /* %r9 = n-1                       */
        lea     -2(%rsi), %r8            /* n-2 interior points             */
        and     $-4, %r8                 /* rounded down to a multiple of 4 */
        inc     %r8                      /* %r8 = 1 + ((n-2) & -4)          */
        add     %rdi, %rdi               /* %rdi = 2 * tsteps half-steps    */
        vmovupd .Lthree(%rip), %ymm2     /* 3.0 in all four lanes           */

        .p2align 4
.Lhalf:                                 /* one half-step: dst[i] = (src[i-1]+src[i]+src[i+1])/3 */
        mov     $1, %eax                 /* i = 1                           */
        cmp     %r8, %rax
        jge     .Lscalar

        .p2align 4
.Lvec:                                   /* 4 interior points per iteration */
        vmovupd -8(%rdx,%rax,8), %ymm0        /* src[i-1 .. i+2]             */
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   /* + src[i .. i+3]             */
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0  /* + src[i+1 .. i+4]           */
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)          /* dst[i .. i+3]               */
        add     $4, %rax
        cmp     %r8, %rax
        jl      .Lvec

.Lscalar:
        cmp     %r9, %rax
        jge     .Lswap

        .p2align 4
.Lsloop:
        vmovsd  -8(%rdx,%rax,8), %xmm0        /* src[i-1]                    */
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   /* + src[i]                    */
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  /* + src[i+1]                  */
        vdivsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)          /* dst[i]                      */
        inc     %rax
        cmp     %r9, %rax
        jl      .Lsloop

.Lswap:
        xchg    %rdx, %rcx               /* source <-> destination          */
        dec     %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section        .note.GNU-stack, "", @progbits
