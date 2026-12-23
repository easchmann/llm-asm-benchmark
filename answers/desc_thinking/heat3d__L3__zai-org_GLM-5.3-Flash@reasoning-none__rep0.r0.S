/*
 * heat3d - 7-point Jacobi stencil for the 3D heat equation.
 *
 *   void heat3d(long tsteps, long n, double *A, double *B);
 *
 * Element (i,j,k) lives at flat index (i*n + j)*n + k.  For tsteps rounds,
 * first, for every interior point (1 <= i,j,k <= n-2):
 *
 *   B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *              + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *              + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *              + A[i][j][k];
 *
 * and then the same update is applied from B back into A.  Boundary
 * elements of both arrays are never written.
 *
 * The per-lane operations and their order are exactly those of the scalar
 * formula (2*c is computed as c+c, which is exact, and multiplication by
 * 0.125 is exact), so results are bit-for-bit identical to a plain C
 * implementation.
 *
 * Vectorization: 256-bit AVX along the contiguous k axis, 4 doubles per
 * iteration, plus a scalar tail for the (n-2) % 4 leftover elements.
 * Only AVX instructions are used (no AVX2, no AVX-512).  No function
 * calls.  GNU as, AT&T syntax, System V AMD64 ABI; n and tsteps are
 * runtime values.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/*
 * UPDATE src, dst - one full stencil sweep, dst <- f(src).
 *
 * Caller guarantees: %rbx = n, %r14 = n*n, %rdi = -(8*n), %rsi = -(8*n*n),
 * %ymm9 = 0.125.
 * Clobbers: %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %r15, %ymm0-%ymm7.
 * Preserves: %rbx, %rsi, %rdi, %r12, %r13, %r14, %ymm9.
 *
 * %r10 holds the flat offset (in elements) of the current [i][j] row.
 */
.macro  UPDATE src, dst
    lea     -2(%rbx), %r15          /* L = n-2 interior columns per row */
    mov     %r15, %rax
    shr     $2, %rax                /* full 4-wide chunks per row       */
    and     $3, %r15                /* scalar tail length (0..3)        */

    lea     (%r14,%rbx,1), %r10     /* flat offset of [1][1][0]         */
    lea     -2(%rbx), %rcx          /* number of i planes               */
.Lui\@:
    lea     -2(%rbx), %r9           /* number of j rows per plane       */
.Luj\@:
    lea     8(\src,%r10,8), %r11    /* &\src[i][j][1]                   */
    lea     8(\dst,%r10,8), %rdx    /* &\dst[i][j][1]                   */

    mov     %rax, %r8               /* vector chunk counter             */
    test    %r8, %r8
    jz      .Lut\@
    .p2align 4
.Luc\@:
    vmovupd (%r11), %ymm1           /* c     = A[i][j][k+0..k+3]        */
    vmovupd -8(%r11), %ymm0         /* A[i][j][k-1..k+2]  (k-1 values)  */
    vmovupd 8(%r11), %ymm2          /* A[i][j][k+1..k+4]  (k+1 values)  */
    vmovupd (%r11,%rdi), %ymm3      /* A[i][j-1][k ..]                  */
    vmovupd (%r11,%rbx,8), %ymm4    /* A[i][j+1][k ..]                  */
    vmovupd (%r11,%rsi), %ymm5      /* A[i-1][j][k ..]                  */
    vmovupd (%r11,%r14,8), %ymm6    /* A[i+1][j][k ..]                  */

    vaddpd  %ymm1, %ymm1, %ymm7     /* 2c (exactly representable)       */

    /* i axis: 0.125*(A[i+1] - 2c + A[i-1]) */
    vsubpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm6, %ymm6
    /* j axis: 0.125*(A[j+1] - 2c + A[j-1]); accumulate t_i + t_j */
    vsubpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    /* k axis: 0.125*(A[k+1] - 2c + A[k-1]); accumulate + t_k */
    vsubpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm9, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    /* finally add the center value */
    vaddpd  %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx)

    add     $32, %r11
    add     $32, %rdx
    dec     %r8
    jnz     .Luc\@

.Lut\@:
    mov     %r15, %r8               /* scalar tail, at most 3 elements  */
    test    %r8, %r8
    jz      .Lun\@
    .p2align 4
.Lus\@:
    vmovsd  (%r11), %xmm1
    vmovsd  -8(%r11), %xmm0
    vmovsd  8(%r11), %xmm2
    vmovsd  (%r11,%rdi), %xmm3
    vmovsd  (%r11,%rbx,8), %xmm4
    vmovsd  (%r11,%rsi), %xmm5
    vmovsd  (%r11,%r14,8), %xmm6

    vaddsd  %xmm1, %xmm1, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6
    vsubsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    vsubsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx)

    add     $8, %r11
    add     $8, %rdx
    dec     %r8
    jnz     .Lus\@

.Lun\@:
    add     %rbx, %r10              /* advance to the next j row        */
    dec     %r9
    jnz     .Luj\@
    add     %rbx, %r10              /* skip to the [i+1] plane, row j=1 */
    add     %rbx, %r10
    dec     %rcx
    jnz     .Lui\@
.endm

    .p2align 4
heat3d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                /* keep %rsp 16-byte aligned */

    mov     %rdi, %rbp              /* tsteps */
    mov     %rsi, %rbx              /* n */
    mov     %rsi, %r14
    imul    %rsi, %r14              /* r14 = n*n */
    mov     %rdx, %r12              /* A */
    mov     %rcx, %r13              /* B */

    vbroadcastsd .LC125(%rip), %ymm9

    mov     %rbx, %rdi
    shl     $3, %rdi
    neg     %rdi                    /* rdi = -(8*n)   : j-1 plane offset */
    mov     %r14, %rsi
    shl     $3, %rsi
    neg     %rsi                    /* rsi = -(8*n*n) : i-1 plane offset */

    test    %rbp, %rbp
    jle     .Ldone
.Lstep:
    UPDATE  %r12, %r13              /* B interior <- f(A) */
    UPDATE  %r13, %r12              /* A interior <- f(B) */
    dec     %rbp
    jnz     .Lstep
.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .balign 8
.LC125:
    .double 0.125
