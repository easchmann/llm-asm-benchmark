    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m
 * rsi = n
 * rdx = A
 * rcx = x
 * r8  = y
 * r9  = tmp   (scratch, m elements)
 */

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---- zero y[0..n-1] ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rsi, %r10
    and     $-4, %r10            /* n rounded down to multiple of 4 */
    je      .Lzero_tail
.Lzero_loop4:
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lzero_loop4
.Lzero_tail:
    cmp     %rsi, %rax
    jae     .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%r8,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Lzero_tail_loop
.Lzero_done:

    /* ---- main loop over rows ---- */
    /* r11 = row pointer into A, r12 = i, r13 = n & -4 (vector bound) */
    mov     %rdx, %r11
    xor     %r12, %r12
    mov     %rsi, %r13
    and     $-4, %r13
    /* byte stride of a row = n*8 */
    mov     %rsi, %r14
    shl     $3, %r14

.Lrow_loop:
    /* ===== pass 1: t = dot(A[i][*], x[*]) ===== */
    vxorpd  %ymm1, %ymm1, %ymm1      /* acc0 */
    vxorpd  %ymm2, %ymm2, %ymm2      /* acc1 */
    xor     %rax, %rax

    /* unroll by 8 doubles */
    mov     %rsi, %rbx
    and     $-8, %rbx
    je      .Ldot_v4
.Ldot_loop8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd 32(%rcx,%rax,8), %ymm6
    vfmadd231pd %ymm5, %ymm3, %ymm1
    vfmadd231pd %ymm6, %ymm4, %ymm2
    add     $8, %rax
    cmp     %rbx, %rax
    jb      .Ldot_loop8

.Ldot_v4:
    vaddpd  %ymm2, %ymm1, %ymm1
    /* remaining multiple-of-4 chunk (at most one) */
    cmp     %r13, %rax
    jae     .Ldot_tail
.Ldot_loop4:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%rcx,%rax,8), %ymm5
    vfmadd231pd %ymm5, %ymm3, %ymm1
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Ldot_loop4

.Ldot_tail:
    /* horizontal sum of ymm1 -> xmm0 */
    vextractf128 $1, %ymm1, %xmm7
    vaddpd  %xmm7, %xmm1, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm0

    cmp     %rsi, %rax
    jae     .Ldot_done
.Ldot_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%rcx,%rax,8), %xmm5
    vfmadd231sd %xmm5, %xmm3, %xmm0
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Ldot_tail_loop
.Ldot_done:

    /* store tmp[i] = t */
    vmovsd  %xmm0, (%r9,%r12,8)

    /* ===== pass 2: y[j] += A[i][j] * t ===== */
    vbroadcastsd %xmm0, %ymm15
    xor     %rax, %rax

    mov     %rsi, %rbx
    and     $-8, %rbx
    je      .Lax_v4
.Lax_loop8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmovupd (%r8,%rax,8), %ymm5
    vmovupd 32(%r8,%rax,8), %ymm6
    vfmadd231pd %ymm15, %ymm3, %ymm5
    vfmadd231pd %ymm15, %ymm4, %ymm6
    vmovupd %ymm5, (%r8,%rax,8)
    vmovupd %ymm6, 32(%r8,%rax,8)
    add     $8, %rax
    cmp     %rbx, %rax
    jb      .Lax_loop8

.Lax_v4:
    cmp     %r13, %rax
    jae     .Lax_tail
.Lax_loop4:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r8,%rax,8), %ymm5
    vfmadd231pd %ymm15, %ymm3, %ymm5
    vmovupd %ymm5, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lax_loop4

.Lax_tail:
    cmp     %rsi, %rax
    jae     .Lax_done
.Lax_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%r8,%rax,8), %xmm5
    vfmadd231sd %xmm0, %xmm3, %xmm5
    vmovsd  %xmm5, (%r8,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Lax_tail_loop
.Lax_done:

    /* advance to next row */
    add     %r14, %r11
    add     $1, %r12
    cmp     %rdi, %r12
    jb      .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
