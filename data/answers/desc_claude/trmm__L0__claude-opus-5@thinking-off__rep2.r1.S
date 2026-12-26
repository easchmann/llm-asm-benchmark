    .text
    .globl trmm
    .type trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * A: m x m, row-major, unit lower triangular (diagonal implicit 1,
 *    only entries A[k*m+i] with k > i are read).
 * B: m x n, row-major, in/out.
 *
 *   for i = 0 .. m-1:
 *       for j = 0 .. n-1:
 *           for k = i+1 .. m-1:
 *               B[i*n+j] += A[k*m+i] * B[k*n+j]
 *           B[i*n+j] *= alpha
 *
 * Row i reads only rows k > i, which have not been written yet when the
 * rows are visited in ascending order, so the plain ascending loop over i
 * reproduces the reference semantics exactly.
 *
 * Register plan (invariant):
 *   r8  = m          (row stride of A, in elements)
 *   r9  = n          (row stride of B, in elements)
 *   r10 = A base
 *   r11 = B base
 *   ymm15 = alpha broadcast
 * Per row i:
 *   r12 = i
 *   rbx = &B[i*n]                 destination row
 *   r13 = &A[(i+1)*m + i]         first A column entry
 *   r14 = &B[(i+1)*n]             first source row
 *   r15 = m-1-i                   number of k steps
 *   (%rsp) = r13 + (m-1-i)*m*8    end sentinel for the A walk
 *                                 (in the 32-byte frame allocated below
 *                                  the saved callee-saved registers)
 * Per column block:
 *   rcx = j, rdx = block limit, rdi = &B[i*n+j]
 * Inner k loop scratch: rsi (A ptr), rax (B ptr)
 */

trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp                   /* scratch slot at (%rsp) */

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15

    mov     %rdi, %r8
    mov     %rsi, %r9
    mov     %rdx, %r10
    mov     %rcx, %r11

    xor     %r12, %r12                  /* i = 0 */

/* =================== loop over rows i =================== */
.Lrow_loop:
    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %rbx         /* &B[i*n] */

    lea     1(%r12), %rax
    imul    %r8, %rax
    add     %r12, %rax
    lea     (%r10,%rax,8), %r13         /* &A[(i+1)*m + i] */

    lea     1(%r12), %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %r14         /* &B[(i+1)*n] */

    mov     %r8, %r15
    sub     %r12, %r15
    dec     %r15                        /* kcount = m-1-i */

    /* A-walk end sentinel = r13 + kcount*m*8 */
    mov     %r15, %rax
    imul    %r8, %rax
    lea     (%r13,%rax,8), %rax
    mov     %rax, (%rsp)

    xor     %rcx, %rcx                  /* j = 0 */

/* ---------- 16 columns per iteration ---------- */
    mov     %r9, %rdx
    and     $-16, %rdx
    test    %rdx, %rdx
    jle     .Lj8_check

.Lj16_loop:
    lea     (%rbx,%rcx,8), %rdi
    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm1
    vmovupd 64(%rdi), %ymm2
    vmovupd 96(%rdi), %ymm3

    test    %r15, %r15
    jle     .Lj16_scale

    mov     %r13, %rsi
    lea     (%r14,%rcx,8), %rax

.Lj16_k:
    vbroadcastsd (%rsi), %ymm4
    vmovupd (%rax), %ymm5
    vmovupd 32(%rax), %ymm6
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd 64(%rax), %ymm7
    vmovupd 96(%rax), %ymm8
    vmulpd  %ymm4, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    lea     (%rsi,%r8,8), %rsi
    lea     (%rax,%r9,8), %rax
    cmp     (%rsp), %rsi
    jne     .Lj16_k

.Lj16_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)

    add     $16, %rcx
    cmp     %rdx, %rcx
    jl      .Lj16_loop

/* ---------- 8 columns ---------- */
.Lj8_check:
    mov     %r9, %rdx
    and     $-8, %rdx
    cmp     %rdx, %rcx
    jge     .Lj4_check

.Lj8_loop:
    lea     (%rbx,%rcx,8), %rdi
    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm1

    test    %r15, %r15
    jle     .Lj8_scale

    mov     %r13, %rsi
    lea     (%r14,%rcx,8), %rax

.Lj8_k:
    vbroadcastsd (%rsi), %ymm4
    vmovupd (%rax), %ymm5
    vmovupd 32(%rax), %ymm6
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    lea     (%rsi,%r8,8), %rsi
    lea     (%rax,%r9,8), %rax
    cmp     (%rsp), %rsi
    jne     .Lj8_k

.Lj8_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)

    add     $8, %rcx
    cmp     %rdx, %rcx
    jl      .Lj8_loop

/* ---------- 4 columns ---------- */
.Lj4_check:
    mov     %r9, %rdx
    and     $-4, %rdx
    cmp     %rdx, %rcx
    jge     .Lj1_check

.Lj4_loop:
    lea     (%rbx,%rcx,8), %rdi
    vmovupd (%rdi), %ymm0

    test    %r15, %r15
    jle     .Lj4_scale

    mov     %r13, %rsi
    lea     (%r14,%rcx,8), %rax

.Lj4_k:
    vbroadcastsd (%rsi), %ymm4
    vmovupd (%rax), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    lea     (%rsi,%r8,8), %rsi
    lea     (%rax,%r9,8), %rax
    cmp     (%rsp), %rsi
    jne     .Lj4_k

.Lj4_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    add     $4, %rcx
    cmp     %rdx, %rcx
    jl      .Lj4_loop

/* ---------- scalar tail ---------- */
.Lj1_check:
    cmp     %r9, %rcx
    jge     .Lrow_next

.Lj1_loop:
    lea     (%rbx,%rcx,8), %rdi
    vmovsd  (%rdi), %xmm0

    test    %r15, %r15
    jle     .Lj1_scale

    mov     %r13, %rsi
    lea     (%r14,%rcx,8), %rax

.Lj1_k:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    lea     (%rsi,%r8,8), %rsi
    lea     (%rax,%r9,8), %rax
    cmp     (%rsp), %rsi
    jne     .Lj1_k

.Lj1_scale:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

    inc     %rcx
    cmp     %r9, %rcx
    jl      .Lj1_loop

.Lrow_next:
    inc     %r12
    cmp     %r8, %r12
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
