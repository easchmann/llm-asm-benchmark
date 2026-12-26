/* atax: y = A^T * (A * x),  tmp = A * x
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n row-major, x and y have n elements, tmp has m elements.
 *
 * Requires: SSE2 / AVX (AVX2 permitted, AVX-512 not used, no FMA used).
 */

        .text
        .globl  atax
        .type   atax, @function
        .align  16
atax:
        pushq   %rbx
        pushq   %rbp

        /* r10 = n & ~3   (multiple-of-4 bound)
         * rbp = n & ~7   (multiple-of-8 bound) */
        movq    %rsi, %r10
        andq    $-4, %r10
        movq    %rsi, %rbp
        andq    $-8, %rbp

        /* ---------------- y[0..n-1] = 0 ---------------- */
        vxorpd  %xmm0, %xmm0, %xmm0          /* zeroes all of ymm0 */
        xorq    %rax, %rax
.Lzero4:
        cmpq    %r10, %rax
        jge     .Lzero1
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4
.Lzero1:
        cmpq    %rsi, %rax
        jge     .Lrows
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero1

        /* ---------------- loop over rows ---------------- */
.Lrows:
        xorq    %r11, %r11                   /* i = 0 */
        movq    %rdx, %rbx                   /* row = A */

.Lrow_loop:
        /* ----- tmp[i] = sum_j A[i][j] * x[j] ----- */
        vxorpd  %xmm1, %xmm1, %xmm1          /* acc0 (ymm1) */
        vxorpd  %xmm2, %xmm2, %xmm2          /* acc1 (ymm2) */
        xorq    %rax, %rax

.Ldot8:
        cmpq    %rbp, %rax
        jge     .Ldot4
        vmovupd (%rbx,%rax,8), %ymm3
        vmovupd 32(%rbx,%rax,8), %ymm4
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $8, %rax
        jmp     .Ldot8

.Ldot4:
        vaddpd  %ymm2, %ymm1, %ymm1
.Ldot4_loop:
        cmpq    %r10, %rax
        jge     .Ldot_hsum
        vmovupd (%rbx,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rax
        jmp     .Ldot4_loop

.Ldot_hsum:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1          /* xmm1 = scalar partial sum */

.Ldot1:
        cmpq    %rsi, %rax
        jge     .Ldot_done
        vmovsd  (%rbx,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        incq    %rax
        jmp     .Ldot1

.Ldot_done:
        vmovsd  %xmm1, (%r9,%r11,8)          /* tmp[i] = dot */
        vbroadcastsd (%r9,%r11,8), %ymm1     /* ymm1 = tmp[i] x4 (AVX1 form) */

        /* ----- y[j] += A[i][j] * tmp[i] ----- */
        xorq    %rax, %rax
.Lax8:
        cmpq    %rbp, %rax
        jge     .Lax4
        vmovupd (%rbx,%rax,8), %ymm3
        vmovupd 32(%rbx,%rax,8), %ymm4
        vmulpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm4, %ymm4
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
        vmovupd %ymm3, (%r8,%rax,8)
        vmovupd %ymm4, 32(%r8,%rax,8)
        addq    $8, %rax
        jmp     .Lax8

.Lax4:
        cmpq    %r10, %rax
        jge     .Lax1
        vmovupd (%rbx,%rax,8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lax4

.Lax1:
        cmpq    %rsi, %rax
        jge     .Lax_done
        vmovsd  (%rbx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r8,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax,8)
        incq    %rax
        jmp     .Lax1

.Lax_done:
        leaq    (%rbx,%rsi,8), %rbx          /* row += n */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow_loop

        vzeroupper
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
