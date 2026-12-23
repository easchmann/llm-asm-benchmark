/*
 * mvt: matrix-vector transpose multiplication
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * x1 += A * y_1
 * x2 += A^T * y_2
 *
 * A is n x n row-major. All arrays have n doubles, n >= 1.
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX (256-bit) and SSE2 instructions. No FMA.
 */
.section .text
.global mvt
.type mvt, @function
mvt:
    /* Registers at entry (System V):
       rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A.
       All caller-saved; we use only caller-saved registers. */

    mov     %rdi, %rax            /* rax = n */
    and     $-4, %rax             /* rax = n & -4  (largest multiple of 4 <= n) */
    xor     %r10, %r10            /* r10 = row index i = 0 */

.Louter:
    cmp     %rdi, %r10            /* if i >= n, exit */
    jge     .Lend

    vxorpd  %ymm2, %ymm2, %ymm2   /* clear dot-product accumulator (4 lanes) */
    vbroadcastsd (%r8,%r10,8), %ymm3  /* broadcast y_2[i] to all 4 lanes */
    vmovsd  (%r8,%r10,8), %xmm3   /* extract scalar y_2[i] into xmm3 for tail */

    xor     %r11, %r11            /* r11 = column index j = 0 */
    test    %rax, %rax
    je      .Lscalar_start        /* skip vector loop if n < 4 */

.Lvec:
    /* Load A[i][j..j+3] */
    vmovupd (%r9,%r11,8), %ymm4
    /* Load y_1[j..j+3] */
    vmovupd (%rcx,%r11,8), %ymm5
    /* ymm5 = A * y_1 */
    vmulpd  %ymm4, %ymm5, %ymm5
    /* ymm2 += ymm5 */
    vaddpd  %ymm5, %ymm2, %ymm2

    /* ymm5 = A * y_2[i] */
    vmulpd  %ymm4, %ymm3, %ymm5
    /* ymm5 += x2[j..j+3] */
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
    /* Store back to x2[j..j+3] */
    vmovupd %ymm5, (%rdx,%r11,8)

    add     $4, %r11              /* j += 4 */
    cmp     %rax, %r11
    jl      .Lvec

.Lscalar_start:
    /* Reduce ymm2 (4 doubles) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4      /* high 128 bits */
    vaddpd  %xmm4, %xmm2, %xmm2        /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2        /* horizontal add: sum of all 4 lanes */
    /* xmm2 now holds dot product of row i with y_1 in low 64 bits */

    /* Tail loop: j from rax to n-1 */
.Lscalar:
    cmp     %rdi, %r11
    jge     .Lscalar_end

    /* sum += A[i][j] * y_1[j] */
    movsd   (%r9,%r11,8), %xmm4
    mulsd   (%rcx,%r11,8), %xmm4
    addsd   %xmm4, %xmm2

    /* x2[j] += A[i][j] * y_2[i] */
    movsd   (%r9,%r11,8), %xmm4
    mulsd   %xmm3, %xmm4              /* xmm3 = y_2[i] */
    addsd   (%rdx,%r11,8), %xmm4
    movsd   %xmm4, (%rdx,%r11,8)

    inc     %r11
    jmp     .Lscalar

.Lscalar_end:
    /* x1[i] += dot product */
    addsd   (%rsi,%r10,8), %xmm2
    movsd   %xmm2, (%rsi,%r10,8)

    /* Advance row pointer: A += n (elements) => bytes += 8*n */
    lea     (%r9,%rdi,8), %r9

    inc     %r10                      /* i++ */
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
