/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each sweep reads one array and writes the other, so the vector loop
 * (4 doubles per AVX iteration) is safe. Each element is computed as
 * ((x[i-1] + x[i]) + x[i+1]) / 3.0, the same operation order and
 * IEEE division as the scalar C expression, so results match exactly.
 * Scalar tail handles the remaining elements.
 */

        .section .rodata
        .align  8
three_const:
        .double 3.0

        .text

/* SWEEP src, dst
 *   for i in [1, n-2]: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 *   Uses r8 = i, r9 = n-1 (exclusive bound), rax as scratch,
 *   ymm15 = broadcast(3.0), xmm14 = 3.0.
 */
        .macro SWEEP src, dst
        mov     $1, %r8
.Lv\@:
        lea     4(%r8), %rax
        cmp     %r9, %rax
        ja      .Lvend\@                /* need i+4 <= n-1 for a 4-wide chunk */
        vmovupd -8(%\src,%r8,8), %ymm0  /* src[i-1..i+2] */
        vmovupd (%\src,%r8,8), %ymm1    /* src[i  ..i+3] */
        vmovupd 8(%\src,%r8,8), %ymm2   /* src[i+1..i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (src[i-1] + src[i]) */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + src[i+1] */
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0 */
        vmovupd %ymm0, (%\dst,%r8,8)
        add     $4, %r8
        jmp     .Lv\@
.Lvend\@:
.Ls\@:
        cmp     %r9, %r8
        jae     .Lsend\@
        vmovsd  -8(%\src,%r8,8), %xmm0
        vaddsd  (%\src,%r8,8), %xmm0, %xmm0
        vaddsd  8(%\src,%r8,8), %xmm0, %xmm0
        vdivsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%\dst,%r8,8)
        inc     %r8
        jmp     .Ls\@
.Lsend\@:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        test    %rdi, %rdi
        jle     .Ldone

        lea     -1(%rsi), %r9           /* r9 = n-1 */
        vbroadcastsd three_const(%rip), %ymm15
        vmovsd  three_const(%rip), %xmm14

        mov     %rdi, %r10              /* r10 = tsteps counter */
.Lt:
        SWEEP   rdx, rcx                /* B from A */
        SWEEP   rcx, rdx                /* A from B */
        dec     %r10
        jnz     .Lt

        vzeroupper
.Ldone:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
