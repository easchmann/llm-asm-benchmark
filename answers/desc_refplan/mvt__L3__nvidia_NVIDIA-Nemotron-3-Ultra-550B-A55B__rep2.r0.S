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
 * Uses AVX2 (256-bit) and SSE2 instructions.
 */
.section .text
.global mvt
.type mvt, @function
mvt:
    /* Registers at entry (System V):
       rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A.
       All caller-saved; we use only caller-saved registers. */

    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n & -4  (largest multiple of 4 <= n) */
    xor     r10, r10            /* r10 = row index i = 0 */

.Louter:
    cmp     r10, rdi            /* if i >= n, exit */
    jge     .Lend

    vxorpd  ymm2, ymm2, ymm2    /* clear dot-product accumulator (4 lanes) */
    vbroadcastsd ymm3, [r8 + 8*r10]  /* broadcast y_2[i] to all 4 lanes */
    vmovsd  xmm3, xmm3          /* extract scalar y_2[i] into xmm3 for tail */

    xor     r11, r11            /* r11 = column index j = 0 */
    test    rax, rax
    je      .Lscalar_start      /* skip vector loop if n < 4 */

.Lvec:
    /* Load A[i][j..j+3] */
    vmovupd ymm4, [r9 + 8*r11]
    /* Load y_1[j..j+3] */
    vmovupd ymm5, [rcx + 8*r11]
    /* ymm2 += ymm4 * ymm5 */
    vfmadd231pd ymm2, ymm4, ymm5

    /* Load x2[j..j+3] */
    vmovupd ymm5, [rdx + 8*r11]
    /* ymm5 += ymm4 * ymm3 (ymm3 = broadcast y_2[i]) */
    vfmadd231pd ymm5, ymm4, ymm3
    /* Store back to x2[j..j+3] */
    vmovupd [rdx + 8*r11], ymm5

    add     r11, 4              /* j += 4 */
    cmp     r11, rax
    jl      .Lvec

.Lscalar_start:
    /* Reduce ymm2 (4 doubles) to scalar in xmm2 */
    vextractf128 xmm4, ymm2, 1      /* high 128 bits */
    vaddpd  xmm2, xmm2, xmm4        /* add high to low */
    vhaddpd xmm2, xmm2, xmm2        /* horizontal add: sum of all 4 lanes */
    /* xmm2 now holds dot product of row i with y_1 in low 64 bits */

    /* Tail loop: j from rax to n-1 */
.Lscalar:
    cmp     r11, rdi
    jge     .Lscalar_end

    /* sum += A[i][j] * y_1[j] */
    movsd   xmm4, [r9 + 8*r11]
    mulsd   xmm4, [rcx + 8*r11]
    addsd   xmm2, xmm4

    /* x2[j] += A[i][j] * y_2[i] */
    movsd   xmm4, [r9 + 8*r11]
    mulsd   xmm4, xmm3              /* xmm3 = y_2[i] */
    addsd   xmm4, [rdx + 8*r11]
    movsd   [rdx + 8*r11], xmm4

    inc     r11
    jmp     .Lscalar

.Lscalar_end:
    /* x1[i] += dot product */
    addsd   xmm2, [rsi + 8*r10]
    movsd   [rsi + 8*r10], xmm2

    /* Advance row pointer: A += n (elements) => bytes += 8*n */
    lea     r9, [r9 + rdi*8]

    inc     r10                     /* i++ */
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
