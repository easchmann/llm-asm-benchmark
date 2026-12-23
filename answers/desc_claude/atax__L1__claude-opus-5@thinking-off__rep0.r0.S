    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 */
atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* y[0..n-1] = 0 */
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0

    /* vector zero loop: 4 doubles at a time */
    mov     %rsi, %r10
    and     $-4, %r10            /* r10 = n & ~3 */
.Lzero_vec:
    cmp     %r10, %rax
    jge     .Lzero_tail
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %rsi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_tail
.Lzero_done:

    /* Main loop over rows i = 0 .. m-1 */
    xor     %r11, %r11           /* r11 = i */
    mov     %rdx, %r12           /* r12 = row pointer = A + i*n */

.Lrow_loop:
    cmp     %rdi, %r11
    jge     .Ldone

    /* ---- Phase 1: dot = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %rax, %rax           /* j */

    /* unrolled by 8 */
    mov     %rsi, %r13
    and     $-8, %r13
.Ldot8:
    cmp     %r13, %rax
    jge     .Ldot4_setup
    vmovupd (%r12,%rax,8), %ymm3
    vmovupd 32(%r12,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd 32(%rcx,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $8, %rax
    jmp     .Ldot8

.Ldot4_setup:
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rsi, %r13
    and     $-4, %r13
.Ldot4:
    cmp     %r13, %rax
    jge     .Ldot_reduce
    vmovupd (%r12,%rax,8), %ymm3
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %rax
    jmp     .Ldot4

.Ldot_reduce:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0  /* xmm0 = partial dot */

.Ldot_tail:
    cmp     %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%r12,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldot_tail

.Ldot_done:
    vmovsd  %xmm0, (%r9,%r11,8)  /* tmp[i] = dot */

    /* ---- Phase 2: y[j] += A[i][j] * dot ---- */
    vbroadcastsd %xmm0, %ymm7    /* ymm7 = dot replicated */
    xor     %rax, %rax

    mov     %rsi, %r13
    and     $-8, %r13
.Lacc8:
    cmp     %r13, %rax
    jge     .Lacc4_setup
    vmovupd (%r12,%rax,8), %ymm3
    vmovupd 32(%r12,%rax,8), %ymm4
    vmovupd (%r8,%rax,8), %ymm5
    vmovupd 32(%r8,%rax,8), %ymm6
    vmulpd  %ymm7, %ymm3, %ymm3
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm5, (%r8,%rax,8)
    vmovupd %ymm6, 32(%r8,%rax,8)
    add     $8, %rax
    jmp     .Lacc8

.Lacc4_setup:
    mov     %rsi, %r13
    and     $-4, %r13
.Lacc4:
    cmp     %r13, %rax
    jge     .Lacc_tail
    vmovupd (%r12,%rax,8), %ymm3
    vmovupd (%r8,%rax,8), %ymm5
    vmulpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lacc4

.Lacc_tail:
    cmp     %rsi, %rax
    jge     .Lacc_done
    vmovsd  (%r12,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    inc     %rax
    jmp     .Lacc_tail

.Lacc_done:
    /* advance row pointer and index */
    lea     (%r12,%rsi,8), %r12
    inc     %r11
    jmp     .Lrow_loop

.Ldone:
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
