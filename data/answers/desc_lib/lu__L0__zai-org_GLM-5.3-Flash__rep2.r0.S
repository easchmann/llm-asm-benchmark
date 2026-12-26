/* call-id: 680087 */
/*
 * long lu(long n, double *A, long *ipiv)
 *
 * rdi = n, rsi = A (row-major n x n), rdx = ipiv (n longs)
 * Right-looking LU factorization with partial pivoting.
 */

    .section .rodata
    .align 16
.Labs:                              /* mask to clear sign bit (fabs via bitwise AND) */
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rdi, %r12              /* r12 = n                     */
    mov     %rsi, %r13              /* r13 = A                     */
    mov     %rdx, %r14              /* r14 = ipiv                  */
    xorl    %ebx, %ebx              /* rbx = info = 0              */
    xorl    %ebp, %ebp              /* rbp = k = 0                 */

.Lkloop:
    cmp     %r12, %rbp              /* k < n ?                     */
    jge     .Ldone

/* ---------------- pivot search: p = argmax_{i>=k} |A[i*n + k]| ---------------- */
    mov     %rbp, %r9               /* r9 = p = k                  */
    lea     1(%rbp), %r10           /* r10 = i = k + 1             */
.Lpiv:
    cmp     %r12, %r10
    jge     .Lpiv_done
    mov     %r10, %rax
    imul    %r12, %rax
    add     %rbp, %rax              /* rax = i*n + k               */
    vmovsd  (%r13,%rax,8), %xmm0
    vandpd  .Labs(%rip), %xmm0, %xmm0   /* |A[i][k]|               */
    mov     %r9, %rdx
    imul    %r12, %rdx
    add     %rbp, %rdx              /* rdx = p*n + k               */
    vmovsd  (%r13,%rdx,8), %xmm1
    vandpd  .Labs(%rip), %xmm1, %xmm1   /* |A[p][k]|               */
    vcomisd %xmm1, %xmm0            /* compare |A[i][k]| vs |A[p][k]| */
    jbe     .Lpiv_skip              /* not strictly greater -> skip (unordered falls here too) */
    mov     %r10, %r9               /* p = i                       */
.Lpiv_skip:
    inc     %r10
    jmp     .Lpiv
.Lpiv_done:
    mov     %r9, (%r14,%rbp,8)      /* ipiv[k] = p                 */

/* ---------------- check pivot value A[p*n + k] != 0.0 ---------------- */
    mov     %r9, %rax
    imul    %r12, %rax
    add     %rbp, %rax
    vmovsd  (%r13,%rax,8), %xmm0
    vpxor   %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0           /* pivot vs 0.0                */
    jne     .Lelim                  /* ordered and != 0 -> eliminate */
    jp      .Lelim                  /* NaN (unordered) counts as != 0 */
    testq   %rbx, %rbx              /* else if (!info) ...         */
    jne     .Lupdate                /* info already set            */
    lea     1(%rbp), %rbx           /* info = k + 1                */
    jmp     .Lupdate

.Lelim:
/* ---------------- swap rows k and p if p != k ---------------- */
    cmp     %rbp, %r9
    je      .Lscale
    mov     %rbp, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rax     /* rax = byte address of row k */
    mov     %r9, %rdx
    imul    %r12, %rdx
    lea     (%r13,%rdx,8), %rdx     /* rdx = byte address of row p */
    xorl    %r11d, %r11d            /* j = 0                       */
.Lswap:
    cmp     %r12, %r11
    jge     .Lscale
    vmovsd  (%rax,%r11,8), %xmm0
    vmovsd  (%rdx,%r11,8), %xmm1
    vmovsd  %xmm0, (%rdx,%r11,8)
    vmovsd  %xmm1, (%rax,%r11,8)
    inc     %r11
    jmp     .Lswap

.Lscale:
/* ---------------- scale column: A[i*n + k] /= A[k*n + k] ---------------- */
    mov     %rbp, %rax
    imul    %r12, %rax
    add     %rbp, %rax
    vmovsd  (%r13,%rax,8), %xmm5    /* xmm5 = pivot                */
    lea     1(%rbp), %r10           /* i = k + 1                   */
.Ldiv:
    cmp     %r12, %r10
    jge     .Lupdate
    mov     %r10, %rax
    imul    %r12, %rax
    add     %rbp, %rax
    vmovsd  (%r13,%rax,8), %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %r10
    jmp     .Ldiv

/* ---------------- trailing update: A[i][j] -= A[i][k] * A[k][j] ---------------- */
/*   i, j in [k+1, n); inner j loop vectorized with AVX (4 doubles / iter).    */
.Lupdate:
    lea     1(%rbp), %rcx           /* rcx = k + 1                 */
    cmp     %r12, %rcx
    jge     .Lnextk                 /* empty suffix                */
    mov     %rbp, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r15
    lea     (%r15,%rcx,8), %r15     /* r15 = &A[k*n + k + 1]       */
    lea     1(%rbp), %r10           /* i = k + 1                   */
.Lui:
    mov     %r10, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rdx     /* rdx = byte base of row i    */
    lea     (%rdx,%rcx,8), %r8      /* r8 = &A[i*n + k + 1]        */
    mov     %r15, %r11              /* r11 = &A[k*n + k + 1]       */
    vmovsd  (%rdx,%rbp,8), %xmm3    /* xmm3 = A[i][k]              */
    vbroadcastsd (%rdx,%rbp,8), %ymm2
    mov     %r12, %r9
    sub     %rcx, %r9               /* r9 = m = n - (k + 1)        */
.Luj:
    cmp     $4, %r9
    jl      .Ltail
    vmovupd (%r8), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1     /* ymm1 = aik * A[k][j..j+3]   */
    vsubpd  %ymm1, %ymm0, %ymm0     /* ymm0 = A[i][j..] - product  */
    vmovupd %ymm0, (%r8)
    add     $32, %r8
    add     $32, %r11
    sub     $4, %r9
    jmp     .Luj
.Ltail:
    test    %r9, %r9
    je      .Lui_end
.Ltl:
    vmovsd  (%r8), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    add     $8, %r8
    add     $8, %r11
    dec     %r9
    jne     .Ltl
.Lui_end:
    inc     %r10
    cmp     %r12, %r10
    jl      .Lui

.Lnextk:
    inc     %rbp
    jmp     .Lkloop

.Ldone:
    mov     %rbx, %rax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   lu, .-lu
