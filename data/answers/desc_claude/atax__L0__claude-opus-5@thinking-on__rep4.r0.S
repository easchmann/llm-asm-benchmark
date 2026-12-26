/* atax: y = A^T * (A * x), tmp = A * x
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n row-major.  Each row is traversed twice (once for the dot
 * product producing tmp[i], once for the rank-1 update of y), which keeps
 * the row resident in cache instead of streaming the whole matrix twice.
 *
 * x86-64 System V, GNU as (AT&T syntax), SSE2/AVX/AVX2 only (no AVX-512,
 * no FMA).
 */

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    push    %rbx
    push    %r12
    push    %r13

    test    %rdi, %rdi              /* m <= 0 ? */
    jle     .Ldone
    test    %rsi, %rsi              /* n <= 0 ? */
    jle     .Ldone

/* ---------------- y[0..n-1] = 0.0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rsi, %r10
    and     $-4, %r10
    je      .Lzero_tail
    .p2align 4
.Lzero_loop:
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lzero_loop
.Lzero_tail:
    cmp     %rsi, %rax
    jae     .Lzero_end
.Lzero_tail_loop:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lzero_tail_loop
.Lzero_end:

/* ---------------- main row loop ---------------- */
    mov     %rsi, %rbx
    shl     $3, %rbx                /* rbx = n*8 = row stride in bytes */
    mov     %rdx, %r11              /* r11 = &A[i*n] */
    xor     %r12, %r12              /* r12 = i */

    .p2align 4
.Lrow:
/* ---- pass 1: tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %rax, %rax
    mov     %rsi, %r13
    and     $-8, %r13
    je      .Ldot4
    .p2align 4
.Ldot8:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd 32(%r11,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rax
    cmp     %r13, %rax
    jb      .Ldot8
.Ldot4:
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     %rsi, %r13
    and     $-4, %r13
    cmp     %r13, %rax
    jae     .Ldot_hsum
    .p2align 4
.Ldot4l:
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Ldot4l
.Ldot_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmp     %rsi, %rax
    jae     .Ldot_done
.Ldot1l:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    cmp     %rsi, %rax
    jb      .Ldot1l
.Ldot_done:
    vmovsd  %xmm0, (%r9,%r12,8)     /* tmp[i] */
    vbroadcastsd %xmm0, %ymm15      /* splat tmp[i] */

/* ---- pass 2: y[j] += A[i][j] * tmp[i] ---- */
    xor     %rax, %rax
    mov     %rsi, %r13
    and     $-8, %r13
    je      .Lax4
    .p2align 4
.Lax8:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd 32(%r11,%rax,8), %ymm3
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vaddpd  32(%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%r8,%rax,8)
    vmovupd %ymm3, 32(%r8,%rax,8)
    add     $8, %rax
    cmp     %r13, %rax
    jb      .Lax8
.Lax4:
    mov     %rsi, %r13
    and     $-4, %r13
    cmp     %r13, %rax
    jae     .Lax1
    .p2align 4
.Lax4l:
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lax4l
.Lax1:
    cmp     %rsi, %rax
    jae     .Lrow_next
.Lax1l:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lax1l

.Lrow_next:
    add     %rbx, %r11              /* next row of A */
    inc     %r12
    cmp     %rdi, %r12
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
