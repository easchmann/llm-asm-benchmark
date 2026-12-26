/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * Arguments (System V AMD64):
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Uses AVX (256-bit) for the bulk of each sweep, scalar SSE/AVX for the tail.
 * Summation order ((s[i-1] + s[i]) + s[i+1]) and a true division by 3.0 are
 * kept so the result is bit-identical to the straightforward C loop.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* ---------------------------------------------------------------------------
 * One sweep: dst[i] = ((src[i-1] + src[i]) + src[i+1]) / 3   for i in [1, n-2]
 *
 * Inputs to the macro:
 *   \s   : base pointer register of the source array
 *   \d   : base pointer register of the destination array
 * Pre-set registers:
 *   r11  = (n-1)*8   -> exclusive byte-offset end of the interior range
 *   r10  = r11 - 32  -> last byte offset at which a 4-wide store still fits
 *   ymm15 = { 3.0, 3.0, 3.0, 3.0 },  xmm14 = 3.0
 * Clobbers: rax, ymm0-ymm2
 * ------------------------------------------------------------------------- */
.macro  SWEEP   s, d
        mov     $8, %rax                /* byte offset of i = 1 */
        cmp     %r10, %rax
        jg      2f                      /* signed: no full vector iteration */

        .p2align 4
1:      /* vector body: handles i .. i+3 */
        vmovupd -8(\s,%rax), %ymm0      /* src[i-1 .. i+2] */
        vmovupd (\s,%rax), %ymm1        /* src[i   .. i+3] */
        vmovupd 8(\s,%rax), %ymm2       /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* src[i-1] + src[i]   */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + src[i+1]          */
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0               */
        vmovupd %ymm0, (\d,%rax)
        add     $32, %rax
        cmp     %r10, %rax
        jle     1b

2:      /* scalar tail */
        cmp     %r11, %rax
        jge     4f

        .p2align 4
3:
        vmovsd  -8(\s,%rax), %xmm0
        vaddsd  (\s,%rax), %xmm0, %xmm0
        vaddsd  8(\s,%rax), %xmm0, %xmm0
        vdivsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (\d,%rax)
        add     $8, %rax
        cmp     %r11, %rax
        jl      3b
4:
.endm

jacobi1d:
        .cfi_startproc
        test    %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Ldone
        cmp     $3, %rsi                /* n < 3 -> nothing to do       */
        jl      .Ldone

        /* r11 = (n-1)*8, r10 = r11 - 32 */
        lea     -1(%rsi), %r11
        shl     $3, %r11
        lea     -32(%r11), %r10

        /* constants */
        vbroadcastsd .LC3(%rip), %ymm15
        vmovsd  .LC3(%rip), %xmm14

        mov     %rdi, %r9               /* remaining time steps */

        .p2align 4
.Ltloop:
        SWEEP   %rdx, %rcx              /* B[i] <- avg of A neighbourhood */
        SWEEP   %rcx, %rdx              /* A[i] <- avg of B neighbourhood */
        dec     %r9
        jnz     .Ltloop

        vzeroupper
.Ldone:
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
