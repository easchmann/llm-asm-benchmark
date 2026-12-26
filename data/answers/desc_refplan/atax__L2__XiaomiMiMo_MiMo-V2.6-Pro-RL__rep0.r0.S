/* atax:  y = A^T (A x)   with A an m x n row-major matrix, x,y of length n, tmp of length m.
 *
 * Register allocation (System V, all caller-saved, nothing is pushed):
 *   rdi = m              (row counter)
 *   rsi = n              (kept for the whole function)
 *   rdx = A[i]           (row pointer, advanced by 8*n per row)
 *   rcx = x              (kept)
 *   r8  = y              (kept)
 *   r9  = &tmp[i]        (advanced by 8 per row)
 *   r10 = j              (column index)
 *   r11 = n & ~3         (end of every 4-wide vector loop)
 *   xmm1 = dot-product sum s, ymm0 = broadcast of s, ymm2..4 = scratch.
 */
    .text
    .globl  atax
    .type   atax, @function

atax:
    movq    %rsi, %r11
    andq    $-4, %r11                  /* r11 = n rounded down to a multiple of 4 */

    /* ---------- y = 0 (its initial contents are undefined) ---------- */
    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scal
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec

.Lclear_scal:
    cmpq    %rsi, %r10
    jge     .Lrows
    vmovsd  %xmm0, (%r8,%r10,8)        /* xmm0 holds +0.0 */
    addq    $1, %r10
    jmp     .Lclear_scal

    /* ---------- for each row i of A ---------- */
.Lrows:
    testq   %rdi, %rdi
    jle     .Ldone

    /* s = A[i] . x : first the vector part, four doubles per iteration */
    vpxor   %ymm1, %ymm1, %ymm1
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_sum
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec

    /* reduce the four lanes of the accumulator into xmm1[0] */
.Ldot_sum:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1        /* xmm1 = [s0+s2, s1+s3] */
    vhaddpd %xmm1, %xmm1, %xmm1        /* xmm1[0] = s            */

    /* scalar tail : the last n mod 4 columns */
.Ldot_scal:
    cmpq    %rsi, %r10
    jge     .Ldot_store
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_scal

.Ldot_store:
    vmovsd  %xmm1, (%r9)               /* tmp[i] = s */

    /* y += A[i]^T * s */
    vbroadcastsd (%r9), %ymm0          /* s in all four lanes */
    xorl    %r10d, %r10d
.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_scal
    vmovupd (%rdx,%r10,8), %ymm2       /* A[i][j .. j+3] */
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  (%r8,%r10,8), %ymm3, %ymm4
    vmovupd %ymm4, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec

.Lupd_scal:
    cmpq    %rsi, %r10
    jge     .Lnext_row
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2        /* xmm1 still holds s */
    vaddsd  (%r8,%r10,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_scal

.Lnext_row:
    leaq    (%rdx,%rsi,8), %rdx        /* next row: A += n doubles */
    addq    $8, %r9                    /* &tmp[i+1] */
    subq    $1, %rdi
    jmp     .Lrows

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
