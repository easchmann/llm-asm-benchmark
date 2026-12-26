/* call-id: 918903 */
/* LU factorisation with partial pivoting, x86-64 / AT&T / SysV ABI
 *
 *   long lu(long n, double *A, long *ipiv)
 *     rdi = n, rsi = A (row-major n x n), rdx = ipiv
 *
 * Returns 0, or k+1 for the first column k with an all-zero pivot candidate.
 */

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type  lu, @function
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              /* n            */
    mov     %rsi, %r15              /* A            */
    mov     %rdx, %rbp              /* ipiv         */
    xor     %eax, %eax              /* result = 0   */

    test    %r14, %r14
    jle     .Ldone

    mov     %r14, %r13
    shl     $3, %r13                /* rowbytes = n*8 */

    vmovapd .Labsmask(%rip), %xmm4  /* abs mask */

    xor     %ecx, %ecx              /* k = 0 */
    mov     %r15, %r12              /* &A[k][k] */

/* ------------------------------------------------------------------ */
.Lkloop:
    /* ---- find pivot row p in rows k..n-1 of column k ---- */
    mov     %rcx, %r9               /* p = k            */
    vxorpd  %xmm1, %xmm1, %xmm1     /* maxabs = 0.0     */
    mov     %rcx, %r8               /* i = k            */
    mov     %r12, %rbx              /* ptr = &A[i][k]   */
.Lscan:
    vmovsd  (%rbx), %xmm0
    vandpd  %xmm4, %xmm0, %xmm0     /* |A[i][k]|        */
    vcomisd %xmm1, %xmm0            /* compare with current max */
    jbe     .Lnoupd                 /* (also taken for NaN) */
    vmovapd %xmm0, %xmm1
    mov     %r8, %r9
.Lnoupd:
    add     %r13, %rbx
    inc     %r8
    cmp     %r14, %r8
    jl      .Lscan

    /* ipiv[k] = p */
    mov     %r9, (%rbp,%rcx,8)

    /* zero column? */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm1
    jne     .Lnonzero

    /* largest entry is zero: record first occurrence, skip the rest */
    test    %rax, %rax
    jnz     .Lnextk
    lea     1(%rcx), %rax
    jmp     .Lnextk

.Lnonzero:
    /* ---- swap rows k and p (full length) if needed ---- */
    cmp     %rcx, %r9
    je      .Lnoswap

    mov     %rcx, %rbx
    imul    %r13, %rbx
    add     %r15, %rbx              /* &A[k][0] */
    mov     %r9, %r8
    imul    %r13, %r8
    add     %r15, %r8               /* &A[p][0] */
    mov     %r14, %r11              /* count = n */
.Lswap4:
    cmp     $4, %r11
    jl      .Lswap1chk
    vmovupd (%rbx), %ymm0
    vmovupd (%r8), %ymm1
    vmovupd %ymm1, (%rbx)
    vmovupd %ymm0, (%r8)
    add     $32, %rbx
    add     $32, %r8
    sub     $4, %r11
    jmp     .Lswap4
.Lswap1chk:
    test    %r11, %r11
    jle     .Lnoswap
.Lswap1:
    vmovsd  (%rbx), %xmm0
    vmovsd  (%r8), %xmm1
    vmovsd  %xmm1, (%rbx)
    vmovsd  %xmm0, (%r8)
    add     $8, %rbx
    add     $8, %r8
    dec     %r11
    jnz     .Lswap1
.Lnoswap:

    /* ---- scale column below diagonal ---- */
    vmovsd  (%r12), %xmm3           /* pivot = A[k][k] */

    mov     %r14, %r11
    sub     %rcx, %r11
    dec     %r11                    /* m = n-1-k */
    jle     .Lnextk

    mov     %r12, %rbx
    mov     %r11, %r8
.Ldiv:
    add     %r13, %rbx              /* &A[i][k] */
    vmovsd  (%rbx), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    dec     %r8
    jnz     .Ldiv

    /* ---- rank-1 update of the trailing submatrix ---- */
    mov     %r12, %rbx              /* &A[k][k] */
    mov     %r11, %r8               /* rows left */
.Lrow:
    add     %r13, %rbx              /* &A[i][k] */
    vbroadcastsd (%rbx), %ymm2      /* l = A[i][k] */
    lea     8(%rbx), %r10           /* &A[i][k+1] */
    lea     8(%r12), %r9            /* &A[k][k+1] */
    mov     %r11, %rdx              /* columns left = n-1-k */
.Lcol4:
    cmp     $4, %rdx
    jl      .Lcol1chk
    vmovupd (%r9), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r10), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    add     $32, %r9
    add     $32, %r10
    sub     $4, %rdx
    jmp     .Lcol4
.Lcol1chk:
    test    %rdx, %rdx
    jle     .Lrowend
.Lcol1:
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r10), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %rdx
    jnz     .Lcol1
.Lrowend:
    dec     %r8
    jnz     .Lrow

.Lnextk:
    add     %r13, %r12
    add     $8, %r12                /* &A[k+1][k+1] */
    inc     %rcx
    cmp     %r14, %rcx
    jl      .Lkloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
