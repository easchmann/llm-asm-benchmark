/*
 * jacobi2d.S --- five point Jacobi stencil over tsteps time steps.
 *
 *      void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n by n row-major double matrices.  Every time step the
 * interior of A is recomputed into B and the interior of B back into A:
 *
 *   D[i][j] = 0.2 * (S[i][j] + S[i][j-1] + S[i][j+1] + S[i+1][j] + S[i-1][j])
 *
 * Boundary rows and columns are read but never written.  The operations per
 * element happen in exactly the order of the C expression (center + left,
 * + right, + down, + up) * 0.2, so results are bit identical to a scalar
 * reference.
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 * Uses AVX (256 and 128 bit forms); no AVX-512, no function calls.
 */

    .text
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function

/*
 * PASS src, dst, lbl --- one whole sweep.  For i, j in [1, n-2]:
 *
 *   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                      + src[i+1][j] + src[i-1][j])
 *
 * Expanded twice (A to B and B to A).  Needs on entry:
 *   %r9  = -row stride, %r12 = +row stride, %r13 = m & ~7,
 *   %r14 = m & 3, %rbx = m (interior rows and columns), %ymm6 = 0.2.
 * Clobbers %rax, %r10, %r11, %r15 and %ymm0-5, 8-13.  Src and dst never
 * overlap, so they may stay in %rdx/%rcx across both expansions.
 */
.macro  PASS src, dst, lbl
    lea     8(\src, %r12), %r10     /* &src[1][1] = src + stride + 8      */
    lea     8(\dst, %r12), %r11     /* &dst[1][1]                         */
    mov     %rbx, %r15              /* number of interior rows            */

.Lrow\lbl:
    mov     %r13, %rax              /* columns handled by the 8-wide loop */
    test    %rax, %rax
    jz      .Lmid\lbl

.Lvec8\lbl:
    /* chunk one: columns j .. j+3 */
    vmovupd    (%r10),       %ymm0  /* center */
    vmovupd    -8(%r10),     %ymm1  /* left   */
    vmovupd    8(%r10),      %ymm2  /* right  */
    vmovupd    (%r10,%r12),  %ymm3  /* down   */
    vmovupd    (%r10,%r9),   %ymm4  /* up     */
    vaddpd     %ymm1, %ymm0, %ymm5  /* + left  */
    vaddpd     %ymm2, %ymm5, %ymm5  /* + right */
    vaddpd     %ymm3, %ymm5, %ymm5  /* + down  */
    vaddpd     %ymm4, %ymm5, %ymm5  /* + up    */
    vmulpd     %ymm6, %ymm5, %ymm5  /* * 0.2   */
    vmovupd    %ymm5, (%r11)
    /* chunk two: columns j+4 .. j+7 */
    vmovupd    32(%r10),       %ymm8
    vmovupd    24(%r10),       %ymm9
    vmovupd    40(%r10),       %ymm10
    vmovupd    32(%r10,%r12),  %ymm11
    vmovupd    32(%r10,%r9),   %ymm12
    vaddpd     %ymm9,  %ymm8,  %ymm13
    vaddpd     %ymm10, %ymm13, %ymm13
    vaddpd     %ymm11, %ymm13, %ymm13
    vaddpd     %ymm12, %ymm13, %ymm13
    vmulpd     %ymm6,  %ymm13, %ymm13
    vmovupd    %ymm13, 32(%r11)
    add     $64, %r10
    add     $64, %r11
    sub     $8, %rax
    jnz     .Lvec8\lbl

.Lmid\lbl:
    test    $4, %rbx                /* exactly one full 4-wide chunk left? */
    jz      .Ltail\lbl
    vmovupd    (%r10),       %ymm0
    vmovupd    -8(%r10),     %ymm1
    vmovupd    8(%r10),      %ymm2
    vmovupd    (%r10,%r12),  %ymm3
    vmovupd    (%r10,%r9),   %ymm4
    vaddpd     %ymm1, %ymm0, %ymm5
    vaddpd     %ymm2, %ymm5, %ymm5
    vaddpd     %ymm3, %ymm5, %ymm5
    vaddpd     %ymm4, %ymm5, %ymm5
    vmulpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, (%r11)
    add     $32, %r10
    add     $32, %r11

.Ltail\lbl:
    mov     %r14, %rax              /* leftover columns: 0..3 */
    test    %rax, %rax
    jz      .Lrowend\lbl
.Lscal\lbl:
    vmovsd     (%r10),      %xmm0    /* center */
    vmovsd     -8(%r10),    %xmm1    /* left   */
    vaddsd     %xmm1, %xmm0, %xmm0
    vmovsd     8(%r10),     %xmm1    /* right  */
    vaddsd     %xmm1, %xmm0, %xmm0
    vmovsd     (%r10,%r12), %xmm1    /* down   */
    vaddsd     %xmm1, %xmm0, %xmm0
    vmovsd     (%r10,%r9),  %xmm1    /* up     */
    vaddsd     %xmm1, %xmm0, %xmm0
    vmulsd     %xmm6, %xmm0, %xmm0   /* * 0.2  */
    vmovsd     %xmm0, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .Lscal\lbl

.Lrowend\lbl:
    add     $16, %r10               /* stride - 8*m = 16 bytes: next row */
    add     $16, %r11
    dec     %r15
    jnz     .Lrow\lbl
.endm

/* ----------------------------------------------------------------------- */

jacobi2d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r12
    shl     $3, %r12                /* row stride in bytes = 8 * n            */
    lea     -2(%rsi), %rbx          /* m = n - 2 (interior rows and columns)  */

    mov     %r12, %r9
    neg     %r9                     /* %r9 = -stride                          */

    mov     %rbx, %r13
    and     $-8, %r13               /* columns for the 8-wide loop            */
    mov     %rbx, %r14
    and     $3, %r14                /* scalar columns                         */

    vmovupd .LC02(%rip), %ymm6      /* 0.2 in every lane, %xmm6 = 0.2         */

    test    %rdi, %rdi
    jz      .Ldone
.Ltime:
PASS    %rdx, %rcx, 1            /* B <-- stencil(A) */
PASS    %rcx, %rdx, 2            /* A <-- stencil(B) */
    dec     %rdi
    jnz     .Ltime
.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata,"a",@progbits
    .balign 32
.LC02:
    .double 0.2, 0.2, 0.2, 0.2

    .section .note.GNU-stack,"",@progbits
