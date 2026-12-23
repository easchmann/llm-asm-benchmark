/* mm3.S — GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B) * (C*D), using E = A*B (ni x nj) and
 * F = C*D (nj x nl) as scratch space.
 *
 * Only AVX (256-bit integer-free) instructions are used; no AVX-512.
 */

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

/* Macro: one row-panel multiply
 *   \accreg  : pointer to current row of accumulator (advanced by r14 each i)
 *   \srcreg  : pointer to current row of left operand   (advanced by r15 each i)
 *   \Breg    : base pointer of right operand
 *   \rowsreg : row counter (counts down)
 *   r14 = number of columns of accumulator (== row stride of right operand)
 *   r15 = k loop count (number of scalar broadcasts)
 */
.macro MATMUL accreg, srcreg, Breg, rowsreg
.Ltop\@:
    /* ---- zero the accumulator row (r14 doubles) ---- */
    mov     %r14, %rsi
    and     $3, %rsi
    mov     %rsi, %r8           /* leftover element count for this row */
    mov     %r14, %r11
    shr     $2, %r11            /* full 4-wide blocks */
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     \accreg, %rdx
    test    %r11, %r11
    jz      .Lzt\@
.Lzv\@:
    vmovupd %ymm0, (%rdx)
    add     $32, %rdx
    dec     %r11
    jnz     .Lzv\@
.Lzt\@:
    test    %r8, %r8
    jz      .Lkd\@
    mov     %rdx, %rax
    mov     %r8, %rsi
.Lzs\@:
    movsd   %xmm0, (%rax)
    add     $8, %rax
    dec     %rsi
    jnz     .Lzs\@
.Lkd\@:
    /* ---- k loop: accumulate row * B into accumulator row ---- */
    xor     %r10d, %r10d
.Lkk\@:
    movsd   (\srcreg,%r10,8), %xmm0     /* scalar factor */
    vbroadcastsd %xmm0, %ymm0
    mov     %r10, %rax
    imul    %r14, %rax
    lea     (\Breg,%rax,8), %rcx        /* row of right operand */
    mov     %r14, %r11
    shr     $2, %r11
    mov     \accreg, %rax
    mov     %rcx, %rdx
    test    %r11, %r11
    jz      .Lj2\@
.Lj1\@:
    vmulpd  (%rdx), %ymm0, %ymm1
    vaddpd  (%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    add     $32, %rax
    add     $32, %rdx
    dec     %r11
    jnz     .Lj1\@
.Lj2\@:
    test    %r8, %r8
    jz      .Lkn\@
    mov     %r14, %rdx
    sub     %r8, %rdx
    lea     (%rcx,%rdx,8), %rdx         /* tail of right-operand row */
    mov     \accreg, %rax
    mov     %r8, %rsi
.Lj3\@:
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rax), %xmm2
    movsd   %xmm2, (%rax)
    add     $8, %rax
    add     $8, %rdx
    dec     %rsi
    jnz     .Lj3\@
.Lkn\@:
    inc     %r10
    cmp     %r15, %r10
    jb      .Lkk\@
    add     %r14, \accreg
    add     %r15, \srcreg
    dec     \rowsreg
    jnz     .Ltop\@
.endm

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp

    /* Save register arguments we need later. */
    mov     %rcx, 0(%rsp)           /* nl */
    mov     %r8,  8(%rsp)           /* nm */

    /* ---------------- E = A (ni x nk) * B (nk x nj) ---------------- */
    mov     %r9, %rbx               /* E base */
    mov     %r9, 24(%rsp)           /* save E base for phase 3 */
    mov     %rsi, %r14              /* nj: columns of E / stride of B */
    mov     %rsi, 16(%rsp)          /* save nj for phase 3 */
    mov     %rdx, %r15              /* nk: k loop count / stride of A */
    mov     16(%rbp), %r12          /* A */
    mov     24(%rbp), %r13          /* B */
    mov     %rdi, %r9               /* row count = ni */
    MATMUL  %rbx, %r12, %r13, %r9

    /* ---------------- F = C (nj x nm) * D (nm x nl) ---------------- */
    mov     32(%rbp), %rbx          /* F base */
    mov     40(%rbp), %r12          /* C */
    mov     48(%rbp), %r13          /* D */
    mov     0(%rsp), %rax
    mov     %rax, %r14              /* nl: columns of F / stride of D */
    mov     8(%rsp), %rax
    mov     %rax, %r15              /* nm: k loop count / stride of C */
    mov     16(%rsp), %rax
    mov     %rax, %r9               /* row count = nj */
    MATMUL  %rbx, %r12, %r13, %r9

    /* ---------------- G = E (ni x nj) * F (nj x nl) ---------------- */
    mov     24(%rsp), %rax
    mov     %rax, %rbx              /* E (left operand, indexed per k) */
    mov     32(%rbp), %r12          /* F base (right operand rows) */
    mov     56(%rbp), %r13          /* G base (accumulator) */
    mov     0(%rsp), %rax
    mov     %rax, %r14              /* nl: columns of G / stride of F */
    mov     16(%rsp), %rax
    mov     %rax, %r15              /* nj: k loop count / stride of E */
    MATMUL  %rbx, %r12, %r13, %rdi  /* row count = ni (still in rdi) */

    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    leave
    ret

    .size   mm3, . - mm3
