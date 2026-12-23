/* call-id: 973846 */
/* long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv, return in rax
 *
 * LU factorisation with partial pivoting, in place, row-major.
 */

    .text
    .globl  lu
    .type   lu, @function
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r13              /* n                     */
    mov     %rsi, %r12              /* A                     */
    mov     %rdx, %r15              /* ipiv                  */
    lea     0(,%rdi,8), %r14        /* row stride in bytes   */
    xor     %eax, %eax              /* info = 0              */
    xor     %ebx, %ebx              /* k = 0                 */

    test    %r13, %r13
    jle     .Ldone

/* ---------------- loop over columns k ---------------- */
.Lkloop:
    cmp     %r13, %rbx
    jge     .Ldone

    /* r10 = &A[k*n]   ; rcx = &A[k*n + k] */
    mov     %rbx, %r10
    imul    %r14, %r10
    add     %r12, %r10
    lea     (%r10,%rbx,8), %rcx

    /* ---- pivot search: rows k .. n-1 of column k ---- */
    vmovsd  .Labsmask(%rip), %xmm2  /* abs mask            */
    vmovsd  .Lmone(%rip), %xmm1     /* maxv = -1.0         */
    mov     %rbx, %r11              /* p = k               */
    mov     %rbx, %r9               /* i = k               */
    mov     %rcx, %r8               /* ptr = &A[i*n+k]     */
.Lpiv:
    cmp     %r13, %r9
    jge     .Lpivdone
    vmovsd  (%r8), %xmm0
    vandpd  %xmm2, %xmm0, %xmm0     /* |A[i][k]|           */
    vcomisd %xmm1, %xmm0            /* compare with maxv   */
    jbe     .Lpivnext
    vmovapd %xmm0, %xmm1
    mov     %r9, %r11               /* p = i               */
.Lpivnext:
    add     %r14, %r8
    inc     %r9
    jmp     .Lpiv
.Lpivdone:

    /* ipiv[k] = p */
    mov     %r11, (%r15,%rbx,8)

    /* if (maxv == 0) -> singular column */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm1
    jp      .Lnonzero
    jne     .Lnonzero

    test    %rax, %rax
    jnz     .Lknext
    lea     1(%rbx), %rax           /* info = k+1 (first only) */
    jmp     .Lknext

.Lnonzero:
    /* ---- swap rows k and p over full length n ---- */
    cmp     %rbx, %r11
    je      .Lnoswap
    mov     %r11, %r9
    imul    %r14, %r9
    add     %r12, %r9               /* &A[p*n]             */
    mov     %r10, %r8               /* &A[k*n]             */
    mov     %r13, %rdi              /* count = n           */
.Lswap4:
    cmp     $4, %rdi
    jl      .Lswaptail
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%r8)
    vmovupd %ymm0, (%r9)
    add     $32, %r8
    add     $32, %r9
    sub     $4, %rdi
    jmp     .Lswap4
.Lswaptail:
    test    %rdi, %rdi
    jz      .Lnoswap
.Lswap1:
    vmovsd  (%r8), %xmm0
    vmovsd  (%r9), %xmm1
    vmovsd  %xmm1, (%r8)
    vmovsd  %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rdi
    jnz     .Lswap1
.Lnoswap:

    /* m = n - k - 1 */
    mov     %r13, %rbp
    sub     %rbx, %rbp
    dec     %rbp
    jle     .Lknext

    vmovsd  (%rcx), %xmm3           /* d = A[k][k]         */
    mov     %rcx, %r8               /* &A[k][k]            */
    lea     (%rcx,%r14), %r9        /* &A[(k+1)][k]        */
    mov     %rbp, %rdi              /* rows remaining      */

/* ---- for each row i below k: scale and update ---- */
.Lrow:
    vmovsd  (%r9), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0     /* f = A[i][k] / d     */
    vmovsd  %xmm0, (%r9)
    vbroadcastsd %xmm0, %ymm0

    lea     8(%r8), %r11            /* &A[k][k+1]          */
    lea     8(%r9), %rsi            /* &A[i][k+1]          */
    mov     %rbp, %r10              /* j count = m         */
.Linner4:
    cmp     $4, %r10
    jl      .Linnertail
    vmovupd (%r11), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %r11
    add     $32, %rsi
    sub     $4, %r10
    jmp     .Linner4
.Linnertail:
    test    %r10, %r10
    jz      .Linnerdone
.Linner1:
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rsi), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %r11
    add     $8, %rsi
    dec     %r10
    jnz     .Linner1
.Linnerdone:
    add     %r14, %r9
    dec     %rdi
    jnz     .Lrow

.Lknext:
    inc     %rbx
    jmp     .Lkloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   lu, .-lu

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
.Lmone:
    .double -1.0

    .section .note.GNU-stack,"",@progbits
