/* heat3d: PolyBench-style 3-D heat stencil, x86-64 / AVX (no FMA, no AVX-512)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *     for (i=1;i<n-1;i++) for (j=1;j<n-1;j++) for (k=1;k<n-1;k++)
 *        B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                   + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                   + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *                   + A[i][j][k];
 *     ... same sweep from B into A ...
 *   }
 *
 * The arithmetic is performed in exactly the above association order so the
 * result is bit-identical to a straightforward C implementation.
 *
 * Register usage inside the sweeps:
 *   rbx = n-2 (interior extent)      rbp = +n*n*8 (i stride, bytes)
 *   r8  = -n*n*8                     r13 = +n*8   (j stride, bytes)
 *   r9  = -n*8                       r12 = dst_base - src_base
 *   rsi = &src[i][1][1]  rdx = &src[i][j][1]  rax = &src[i][j][k]
 *   rcx = i counter      r10 = j counter      r11 = k counter
 *   rdi = remaining time steps       ymm15 = broadcast 0.125
 */

        .text

/* ------------------------------------------------------------------ */
/* One full sweep over the interior: dst[...] = stencil(src[...])      */
/* ------------------------------------------------------------------ */
.macro  STENCIL_SWEEP src, dst
        mov     \dst, %r12                /* r12 = dst - src (byte delta) */
        sub     \src, %r12
        lea     (\src,%rbp,1), %rsi       /* rsi = &src[1][1][1]          */
        add     %r13, %rsi
        add     $8, %rsi
        mov     %rbx, %rcx                /* i = n-2 iterations           */
.Li\@:
        mov     %rsi, %rdx                /* &src[i][1][1]                */
        mov     %rbx, %r10                /* j = n-2 iterations           */
.Lj\@:
        mov     %rdx, %rax                /* &src[i][j][1]                */
        mov     %rbx, %r11                /* k count = n-2                */

        cmp     $4, %r11
        jb      2f
        /* ---- vectorized k loop: 4 doubles per iteration ---- */
1:
        vmovupd (%rax), %ymm0             /* c   = src[i][j][k]           */
        vaddpd  %ymm0, %ymm0, %ymm1       /* 2c                           */

        vmovupd (%rax,%rbp,1), %ymm2      /* src[i+1][j][k]               */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax,%r8,1), %ymm2, %ymm2  /* + src[i-1][j][k]  -> ti    */

        vmovupd (%rax,%r13,1), %ymm3      /* src[i][j+1][k]               */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax,%r9,1), %ymm3, %ymm3  /* + src[i][j-1][k]  -> tj    */

        vmovupd 8(%rax), %ymm4            /* src[i][j][k+1]               */
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rax), %ymm4, %ymm4    /* + src[i][j][k-1]  -> tk      */

        vmulpd  %ymm15, %ymm2, %ymm2      /* 0.125*ti                     */
        vmulpd  %ymm15, %ymm3, %ymm3      /* 0.125*tj                     */
        vmulpd  %ymm15, %ymm4, %ymm4      /* 0.125*tk                     */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2       /* + c                          */
        vmovupd %ymm2, (%rax,%r12,1)      /* -> dst[i][j][k]              */

        add     $32, %rax
        sub     $4, %r11
        cmp     $4, %r11
        jae     1b
2:
        test    %r11, %r11
        jz      3f
        /* ---- scalar remainder ---- */
4:
        vmovsd  (%rax), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%rax,%rbp,1), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax,%r8,1), %xmm2, %xmm2

        vmovsd  (%rax,%r13,1), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rax,%r9,1), %xmm3, %xmm3

        vmovsd  8(%rax), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rax), %xmm4, %xmm4

        vmulsd  %xmm15, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax,%r12,1)

        add     $8, %rax
        dec     %r11
        jnz     4b
3:
        add     %r13, %rdx                /* next j row                   */
        dec     %r10
        jnz     .Lj\@

        add     %rbp, %rsi                /* next i plane                 */
        dec     %rcx
        jnz     .Li\@
.endm

/* ------------------------------------------------------------------ */
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdx, %r14                /* A */
        mov     %rcx, %r15                /* B */

        mov     %rsi, %r13
        shl     $3, %r13                  /* sj = n*8            */
        mov     %rsi, %rax
        imul    %rsi, %rax
        shl     $3, %rax
        mov     %rax, %rbp                /* si = n*n*8          */

        mov     %r13, %r9
        neg     %r9                       /* -sj                 */
        mov     %rbp, %r8
        neg     %r8                       /* -si                 */

        mov     %rsi, %rbx
        sub     $2, %rbx                  /* interior extent     */
        jle     .Lend
        test    %rdi, %rdi
        jle     .Lend

        vbroadcastsd .LC0125(%rip), %ymm15

        .p2align 4
.Ltloop:
        STENCIL_SWEEP %r14, %r15          /* A -> B */
        STENCIL_SWEEP %r15, %r14          /* B -> A */
        dec     %rdi
        jnz     .Ltloop

.Lend:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.LC0125:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
