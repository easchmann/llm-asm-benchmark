/* trmm: B := alpha * A^T * B
 *   A: m x m, unit lower triangular (row-major, m columns)
 *   B: m x n, row-major
 *
 * C(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
 * then C(i,j) *= alpha
 *
 * Rows are processed in increasing i, so rows k > i are still the
 * original (un-updated) values when they are needed.
 *
 * System V AMD64:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm15          /* ymm15 = alpha broadcast        */

    mov     %rsi, %r8
    shl     $3, %r8                     /* r8 = n*8  : B row stride bytes */
    mov     %rdi, %r9
    shl     $3, %r9                     /* r9 = m*8  : A row stride bytes */

    xor     %r10, %r10                  /* i = 0                          */
    mov     %rcx, %r11                  /* r11 = &B[i][0]                 */
    mov     %rdx, %r13
    add     %r9, %r13                   /* r13 = &A[(i+1)*m + i]          */

.Louter:
    mov     %rdi, %rbx
    sub     %r10, %rbx
    dec     %rbx                        /* rbx = kcnt = m-1-i             */
    xor     %r14, %r14                  /* j offset in bytes              */

/* ---------------- 8 doubles per iteration ---------------- */
.Lj8:
    lea     64(%r14), %rax
    cmp     %r8, %rax
    ja      .Lj8done

    vmovupd (%r11,%r14), %ymm0
    vmovupd 32(%r11,%r14), %ymm1
    test    %rbx, %rbx
    jle     .L8scale

    mov     %r13, %rax                  /* pA = &A[(i+1)*m + i]           */
    lea     (%r11,%r8), %r12
    add     %r14, %r12                  /* pB = &B[i+1][j]                */
    mov     %rbx, %r15
.L8k:
    vbroadcastsd (%rax), %ymm2
    vmulpd  (%r12), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%r12), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     %r9, %rax
    add     %r8, %r12
    dec     %r15
    jnz     .L8k
.L8scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r11,%r14)
    vmovupd %ymm1, 32(%r11,%r14)
    add     $64, %r14
    jmp     .Lj8
.Lj8done:

/* ---------------- 4 doubles (at most once) ---------------- */
    lea     32(%r14), %rax
    cmp     %r8, %rax
    ja      .Lj4done

    vmovupd (%r11,%r14), %ymm0
    test    %rbx, %rbx
    jle     .L4scale

    mov     %r13, %rax
    lea     (%r11,%r8), %r12
    add     %r14, %r12
    mov     %rbx, %r15
.L4k:
    vbroadcastsd (%rax), %ymm2
    vmulpd  (%r12), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     %r9, %rax
    add     %r8, %r12
    dec     %r15
    jnz     .L4k
.L4scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r14)
    add     $32, %r14
.Lj4done:

/* ---------------- scalar tail ---------------- */
.Lj1:
    cmp     %r8, %r14
    jae     .Lj1done

    vmovsd  (%r11,%r14), %xmm1
    test    %rbx, %rbx
    jle     .L1scale

    mov     %r13, %rax
    lea     (%r11,%r8), %r12
    add     %r14, %r12
    mov     %rbx, %r15
.L1k:
    vmovsd  (%rax), %xmm2
    vmulsd  (%r12), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     %r9, %rax
    add     %r8, %r12
    dec     %r15
    jnz     .L1k
.L1scale:
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r14)
    add     $8, %r14
    jmp     .Lj1
.Lj1done:

/* ---------------- next row ---------------- */
    add     %r8, %r11                   /* B row i+1                      */
    add     %r9, %r13
    add     $8, %r13                    /* &A[(i+2)*m + (i+1)]            */
    inc     %r10
    cmp     %rdi, %r10
    jb      .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
