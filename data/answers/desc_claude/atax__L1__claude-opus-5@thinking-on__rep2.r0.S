/* call-id: 491871 */
/* atax: y = A^T * (A * x),  tmp = A * x
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n, row-major.  x,y have n elements, tmp has m elements.
 * Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

/* ---------------- y[0..n-1] = 0 ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        movq    %rsi, %r10
        andq    $-4, %r10
.Lzero_v:
        cmpq    %r10, %rax
        jge     .Lzero_s
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_v
.Lzero_s:
        cmpq    %rsi, %rax
        jge     .Lzero_done
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero_s
.Lzero_done:

/* ---------------- main row loop ---------------- */
        movq    %rdx, %r11              /* r11 = pointer to current row    */
        xorq    %rbx, %rbx              /* rbx = i                         */

        .p2align 4
.Lrow:
/* ---- tmp[i] = sum_j A[i][j]*x[j] ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %rax, %rax
        movq    %rsi, %r10
        andq    $-8, %r10

        .p2align 4
.Ldot8:
        cmpq    %r10, %rax
        jge     .Ldot4pre
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd 32(%r11,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        jmp     .Ldot8

.Ldot4pre:
        vaddpd  %ymm1, %ymm0, %ymm0
        movq    %rsi, %r10
        andq    $-4, %r10
.Ldot4:
        cmpq    %r10, %rax
        jge     .Ldot_hsum
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .Ldot4

.Ldot_hsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_s:
        cmpq    %rsi, %rax
        jge     .Ldot_store
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        jmp     .Ldot_s

.Ldot_store:
        vmovsd  %xmm0, (%r9,%rbx,8)             /* tmp[i] */
        vbroadcastsd %xmm0, %ymm15              /* t broadcast            */

/* ---- y[j] += A[i][j] * t ---- */
        xorq    %rax, %rax
        movq    %rsi, %r10
        andq    $-8, %r10

        .p2align 4
.Lax8:
        cmpq    %r10, %rax
        jge     .Lax4pre
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd 32(%r11,%rax,8), %ymm3
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  (%r8,%rax,8), %ymm2, %ymm2
        vaddpd  32(%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm2, (%r8,%rax,8)
        vmovupd %ymm3, 32(%r8,%rax,8)
        addq    $8, %rax
        jmp     .Lax8

.Lax4pre:
        movq    %rsi, %r10
        andq    $-4, %r10
.Lax4:
        cmpq    %r10, %rax
        jge     .Lax_s
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  (%r8,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lax4

.Lax_s:
        cmpq    %rsi, %rax
        jge     .Lnext_row
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  (%r8,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rax,8)
        incq    %rax
        jmp     .Lax_s

.Lnext_row:
        leaq    (%r11,%rsi,8), %r11             /* advance one row        */
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
