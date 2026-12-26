/* bicg: s = A^T * r ; q = A * p
 * A is n x m, row-major: A[i*m + j]
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10           /* r pointer (7th arg) */
    pushq   %rbx

    movq    %rdi, %rbx              /* rbx = m*8  (row size in bytes) */
    shlq    $3, %rbx
    movq    %rbx, %r11
    andq    $-32, %r11              /* r11 = vectorized byte limit (4 doubles/iter) */

    /* ---- s[0..m-1] = 0 ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Lzero:
    vmovsd  %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    %rbx, %rax
    jb      .Lzero

    /* ---- for each row i: s += r[i]*A[i][*] ; q[i] = A[i][*] . p ---- */
.Lrow:
    vbroadcastsd (%r10), %ymm0      /* ymm0 = r[i] broadcast */
    vxorpd  %ymm1, %ymm1, %ymm1     /* q accumulator */
    xorq    %rax, %rax
    testq   %r11, %r11
    jz      .Lhsum

.Lvec:
    vmovupd (%rdx,%rax), %ymm2      /* A[i][j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm3     /* r[i]*A */
    vaddpd  (%rcx,%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)      /* s[j..] += r[i]*A */
    vmulpd  (%r9,%rax), %ymm2, %ymm4/* A*p */
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .Lvec

.Lhsum:
    /* horizontal sum of ymm1 into xmm1 low lane */
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1

    cmpq    %rbx, %rax
    jae     .Lstore
.Lsc:
    vmovsd  (%rdx,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm3
    vaddsd  (%rcx,%rax), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax)
    vmulsd  (%r9,%rax), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    addq    $8, %rax
    cmpq    %rbx, %rax
    jb      .Lsc

.Lstore:
    vmovsd  %xmm1, (%r8)            /* q[i] */
    addq    %rbx, %rdx              /* next row of A */
    addq    $8, %r8
    addq    $8, %r10
    decq    %rsi
    jnz     .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
