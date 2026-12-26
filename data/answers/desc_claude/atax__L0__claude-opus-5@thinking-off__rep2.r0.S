    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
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
    and     $-4, %r10            /* n & ~3 */
    vxorpd  %ymm1, %ymm1, %ymm1
.Lzero4:
    cmp     %r10, %rax
    jge     .Lzero1_pre
    vmovupd %ymm1, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1_pre:
.Lzero1:
    cmp     %rsi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero1
.Lzero_done:

    /* ---- main loop over rows ---- */
    /* r11 = row pointer into A, r12 = i, r13 = n*8 (row stride bytes) */
    mov     %rdx, %r11
    xor     %r12, %r12
    mov     %rsi, %r13
    shl     $3, %r13

.Lrow_loop:
    cmp     %rdi, %r12
    jge     .Ldone

    /* ----- pass 1: t = sum_j A[i][j] * x[j] ----- */
    vxorpd  %ymm2, %ymm2, %ymm2      /* acc0 */
    vxorpd  %ymm3, %ymm3, %ymm3      /* acc1 */
    vxorpd  %ymm4, %ymm4, %ymm4      /* acc2 */
    vxorpd  %ymm5, %ymm5, %ymm5      /* acc3 */

    xor     %rax, %rax
    mov     %rsi, %rbx
    and     $-16, %rbx                /* n & ~15 */

.Ldot16:
    cmp     %rbx, %rax
    jge     .Ldot4_pre
    vmovupd (%r11,%rax,8),   %ymm6
    vmovupd 32(%r11,%rax,8), %ymm7
    vmovupd 64(%r11,%rax,8), %ymm8
    vmovupd 96(%r11,%rax,8), %ymm9
    vmulpd  (%rcx,%rax,8),   %ymm6, %ymm6
    vmulpd  32(%rcx,%rax,8), %ymm7, %ymm7
    vmulpd  64(%rcx,%rax,8), %ymm8, %ymm8
    vmulpd  96(%rcx,%rax,8), %ymm9, %ymm9
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    add     $16, %rax
    jmp     .Ldot16

.Ldot4_pre:
    mov     %rsi, %rbx
    and     $-4, %rbx
.Ldot4:
    cmp     %rbx, %rax
    jge     .Ldot1_pre
    vmovupd (%r11,%rax,8), %ymm6
    vmulpd  (%rcx,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    add     $4, %rax
    jmp     .Ldot4

.Ldot1_pre:
    /* horizontal reduce ymm2..ymm5 */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2        /* xmm2 = partial scalar sum */

.Ldot1:
    cmp     %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  (%rcx,%rax,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    inc     %rax
    jmp     .Ldot1

.Ldot_done:
    /* store tmp[i] */
    vmovsd  %xmm2, (%r9,%r12,8)

    /* ----- pass 2: y[j] += A[i][j] * t ----- */
    vbroadcastsd %xmm2, %ymm10          /* t in all lanes */

    xor     %rax, %rax
    mov     %rsi, %rbx
    and     $-16, %rbx
.Lax16:
    cmp     %rbx, %rax
    jge     .Lax4_pre
    vmovupd (%r11,%rax,8),   %ymm6
    vmovupd 32(%r11,%rax,8), %ymm7
    vmovupd 64(%r11,%rax,8), %ymm8
    vmovupd 96(%r11,%rax,8), %ymm9
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm10, %ymm7, %ymm7
    vmulpd  %ymm10, %ymm8, %ymm8
    vmulpd  %ymm10, %ymm9, %ymm9
    vaddpd  (%r8,%rax,8),   %ymm6, %ymm6
    vaddpd  32(%r8,%rax,8), %ymm7, %ymm7
    vaddpd  64(%r8,%rax,8), %ymm8, %ymm8
    vaddpd  96(%r8,%rax,8), %ymm9, %ymm9
    vmovupd %ymm6, (%r8,%rax,8)
    vmovupd %ymm7, 32(%r8,%rax,8)
    vmovupd %ymm8, 64(%r8,%rax,8)
    vmovupd %ymm9, 96(%r8,%rax,8)
    add     $16, %rax
    jmp     .Lax16

.Lax4_pre:
    mov     %rsi, %rbx
    and     $-4, %rbx
.Lax4:
    cmp     %rbx, %rax
    jge     .Lax1
    vmovupd (%r11,%rax,8), %ymm6
    vmulpd  %ymm10, %ymm6, %ymm6
    vaddpd  (%r8,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lax4

.Lax1:
    cmp     %rsi, %rax
    jge     .Lax_done
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  (%r8,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,8)
    inc     %rax
    jmp     .Lax1

.Lax_done:
    add     %r13, %r11
    inc     %r12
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
