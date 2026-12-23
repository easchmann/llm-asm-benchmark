/*
 * atax: y = A^T (A x)
 *
 * System V AMD64 ABI arguments:
 *   rdi = m   (number of rows of A)
 *   rsi = n   (number of columns of A / length of x and y)
 *   rdx = A   (m x n, row-major, doubles)
 *   rcx = x   (n doubles)
 *   r8  = y   (n doubles, output only)
 *   r9  = tmp (m doubles, scratch: holds A*x)
 *
 * Registers used:
 *   rdi  = remaining row count
 *   rsi  = n
 *   rdx  = pointer to the current row of A
 *   rcx  = x
 *   r8   = y
 *   r9   = pointer to tmp[i]
 *   r10  = column index j
 *   r11  = n & ~3   (end of the 4-wide vector parts)
 *   rax  = 8*n      (row stride in bytes)
 *   ymm0 = zero, ymm1 = dot-product acc (4 lanes),
 *   ymm2 = broadcast scalar s, ymm3 = temp
 *
 * All arrays are only 8-byte aligned, so every vector access is unaligned
 * (vmovupd). No stack usage, no calls. AVX only (no AVX-512, no FMA).
 */
        .text
        .globl  atax
        .type   atax, @function
atax:
        lea     0(,%rsi,8), %rax        /* rax = 8*n = row stride */
        mov     %rsi, %r11
        and     $-4, %r11               /* r11 = n & ~3 */

        /* ---------- clear y (its initial contents are undefined) ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %r10, %r10
.Lclr_vec:
        cmp     %r11, %r10
        jge     .Lclr_sca
        vmovupd %ymm0, (%r8,%r10,8)     /* clear 4 columns */
        addq    $4, %r10
        jmp     .Lclr_vec
.Lclr_sca:
        cmp     %rsi, %r10
        jge     .Lrow_test
        vmovsd  %xmm0, (%r8,%r10,8)     /* clear 1 column */
        incq    %r10
        jmp     .Lclr_sca

        /* ---------- main loop over the rows of A ---------- */
.Lrow_test:
        testq   %rdi, %rdi
        jle     .Ldone
.Lrow:
        /* ---- s = dot(A[i], x), summed in 4 vector lanes + scalar tail ---- */
        vxorpd  %ymm1, %ymm1, %ymm1
        xor     %r10, %r10
.Ldot_vec:
        cmp     %r11, %r10
        jge     .Ldot_hsum
        vmovupd (%rdx,%r10,8), %ymm2    /* A[i][j..j+3] */
        vmulpd  (%rcx,%r10,8), %ymm2, %ymm2   /* * x[j..j+3] */
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $4, %r10
        jmp     .Ldot_vec
.Ldot_hsum:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* xmm1[0] = scalar sum */
.Ldot_sca:
        cmp     %rsi, %r10
        jge     .Ldot_store
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r10
        jmp     .Ldot_sca
.Ldot_store:
        vmovsd  %xmm1, (%r9)             /* tmp[i] = s */
        vbroadcastsd (%r9), %ymm2        /* ymm2 = [s,s,s,s] */

        /* ---- y[j] += A[i][j] * s for all j ---- */
        xor     %r10, %r10
.Ly_vec:
        cmp     %r11, %r10
        jge     .Ly_sca
        vmovupd (%rdx,%r10,8), %ymm3    /* A[i][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3     /* * s */
        vaddpd  (%r8,%r10,8), %ymm3, %ymm3  /* + y[j..j+3] */
        vmovupd %ymm3, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Ly_vec
.Ly_sca:
        cmp     %rsi, %r10
        jge     .Lrow_next
        vmovsd  (%rdx,%r10,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r8,%r10,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%r10,8)
        incq    %r10
        jmp     .Ly_sca

.Lrow_next:
        addq    %rax, %rdx              /* next row of A */
        addq    $8, %r9                 /* next tmp[i] */
        decq    %rdi
        jg      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
