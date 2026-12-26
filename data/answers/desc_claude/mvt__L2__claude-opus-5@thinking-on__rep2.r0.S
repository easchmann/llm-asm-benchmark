/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * SysV args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 *
 * Strategy: single pass over A, fused per row i:
 *     s        = sum_j A[i][j]*y_1[j]        -> x1[i] += s
 *     x2[j]   += A[i][j]*y_2[i]              (axpy over the row)
 * The j range is blocked (1024 doubles) so that the active slices of
 * y_1 and x2 stay resident in cache for large n, while A is still read
 * exactly once in (block-)row-major order.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl  mvt
    .type   mvt, @function

#define BLOCK 1024

mvt:
    test    %rdi, %rdi
    jle     .Lret0

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    lea     0(,%rdi,8), %rbx          /* row stride in bytes = 8*n          */
    xor     %r12, %r12                /* jstart = 0                         */

/* ---------------- loop over column blocks ---------------- */
.Lblk:
    lea     BLOCK(%r12), %r13         /* jend = jstart + BLOCK              */
    cmp     %rdi, %r13
    cmova   %rdi, %r13                /* jend = min(jend, n)                */

    mov     %r13, %r14
    sub     %r12, %r14                /* len = jend - jstart                */
    mov     %r14, %r15
    and     $-4, %r15
    and     $-8, %r14
    add     %r12, %r14                /* limit8 = jstart + (len & ~7)       */
    add     %r12, %r15                /* limit4 = jstart + (len & ~3)       */

    mov     %r9, %r11                 /* row pointer = A + i*n (i = 0)      */
    xor     %r10, %r10                /* i = 0                              */

/* ---------------- loop over rows ---------------- */
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0       /* dot accumulator 0                  */
    vxorpd  %ymm1, %ymm1, %ymm1       /* dot accumulator 1                  */
    vbroadcastsd (%r8,%r10,8), %ymm2  /* t = y_2[i]                         */

    mov     %r12, %rax                /* j = jstart                         */

    cmp     %r14, %rax
    jae     .L4chk

/* ---- 8 doubles per iteration ---- */
    .p2align 4
.L8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4

    vmulpd  (%rcx,%rax,8), %ymm3, %ymm5
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1

    vmulpd  %ymm2, %ymm3, %ymm7
    vmulpd  %ymm2, %ymm4, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm7, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)

    add     $8, %rax
    cmp     %r14, %rax
    jb      .L8

.L4chk:
    cmp     %r15, %rax
    jae     .Lhsum

/* ---- 4 doubles per iteration ---- */
    .p2align 4
.L4:
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm3, %ymm7
    vaddpd  (%rdx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .L4

/* ---- horizontal reduction of the dot product ---- */
.Lhsum:
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0      /* s (scalar) in xmm0             */

/* ---- scalar remainder of this block ---- */
    cmp     %r13, %rax
    jae     .Lstore
    .p2align 4
.Lsc:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lsc

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0   /* x1[i] += s                     */
    vmovsd  %xmm0, (%rsi,%r10,8)

    add     %rbx, %r11                    /* next row of A                  */
    add     $1, %r10
    cmp     %rdi, %r10
    jb      .Lrow

    mov     %r13, %r12                    /* jstart = jend                  */
    cmp     %rdi, %r12
    jb      .Lblk

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
.Lret0:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
