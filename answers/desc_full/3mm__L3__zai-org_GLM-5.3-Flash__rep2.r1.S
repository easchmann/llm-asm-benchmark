/* mm3.S — GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B) * (C*D), using E = A*B (ni x nj) and
 * F = C*D (nj x nl) as scratch space.  AVX only (no AVX-512).
 */

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

/* Macro: naive row-panel multiply  Cacc = L * R
 *   \accreg  : base pointer of accumulator  (advanced by r14 * 8 each row)
 *   \srcreg  : base pointer of left operand (advanced by r15 * 8 each row)
 *   \Breg    : base pointer of right operand (row stride r14 doubles)
 *   \rowsreg : row counter (counts down)
 *   r14 = number of columns of accumulator == row stride of right operand
 *   r15 = k loop count == row stride (doubles) of left operand
 * Clobbers rax, rcx, rdx, rsi, rdi?? no: rdi, r8, r10, r11, xmm0-2.
 * NOTE: never touches rdi, so rdi may serve as \rowsreg.
 */
.macro MATMUL accreg, srcreg, Breg, rowsreg
.Ltop\@:
    /* ---- zero the accumulator row (\accreg, r14 doubles) ---- */
    mov     %r14, %rsi
    and     $3, %rsi             /* leftover scalar count (r14 & 3) */
    mov     %rsi, %r8
    mov     %r14, %r11
    shr     $2, %r11             /* full 4-wide blocks */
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
    test    %rsi, %rsi
    jz      .Lkd\@
.Lzs\@:
    movsd   %xmm0, (%rdx)
    add     $8, %rdx
    dec     %rsi
    jnz     .Lzs\@
.Lkd\@:
    /* ---- k loop: acc_row += A_row[k] * B_row[k] ---- */
    xor     %r10d, %r10d
.Lkk\@:
    vbroadcastsd (\srcreg,%r10,8), %ymm0   /* scalar factor */
    mov     %r10, %rax
    imul    %r14, %rax
    lea     (\Breg,%rax,8), %rcx           /* row k of right operand */
    mov     %r14, %r11
    shr     $2, %r11
    mov     \accreg, %rax
    mov     %rcx, %rdx
    test    %r11, %r11
    jz      .Ljt\@
.Ljv\@:
    vmulpd  (%rdx), %ymm0, %ymm1
    vaddpd  (%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    add     $32, %rax
    add     $32, %rdx
    dec     %r11
    jnz     .Ljv\@
.Ljt\@:
    /* scalar tail: last r8 elements, at offset (r14 - r8) in BOTH rows */
    test    %r8, %r8
    jz      .Lkn\@
    mov     %r14, %rdx
    sub     %r8, %rdx                      /* elements already done */
    lea     (%rcx,%rdx,8), %rcx            /* tail of right-operand row */
    mov     \accreg, %rax
    lea     (%rax,%rdx,8), %rax            /* tail of accumulator row */
    mov     %r8, %rsi
.Ljs\@:
    movsd   (%rcx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rax), %xmm2
    movsd   %xmm2, (%rax)
    add     $8, %rax
    add     $8, %rcx
    dec     %rsi
    jnz     .Ljs\@
.Lkn\@:
    inc     %r10
    cmp     %r15, %r10
    jb      .Lkk\@
    /* advance accreg by r14 doubles, srcreg by r15 doubles (in BYTES) */
    lea     (\accreg,%r14,8), %rax
    mov     %rax, \accreg
    lea     (\srcreg,%r15,8), %rax
    mov     %rax, \srcreg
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

    /* ---------------- E = A (ni x nk) * B (nk x nj) ----------------
     * acc = E,  src = A (row stride nk),  right = B (row stride nj) */
    mov     %r9, %rbx               /* E base (accumulator) */
    mov     %r9, 24(%rsp)           /* save E base for phase 3 */
    mov     %rsi, %r14              /* nj: columns of E / stride of B */
    mov     %rsi, 16(%rsp)          /* save nj for phase 3 */
    mov     %rdx, %r15              /* nk: k loop count / stride of A */
    mov     16(%rbp), %r12          /* A */
    mov     24(%rbp), %r13          /* B */
    mov     %rdi, %r9               /* row count = ni */
    MATMUL  %rbx, %r12, %r13, %r9

    /* ---------------- F = C (nj x nm) * D (nm x nl) ----------------
     * acc = F,  src = C (row stride nm),  right = D (row stride nl) */
    mov     32(%rbp), %rbx          /* F base (accumulator) */
    mov     40(%rbp), %r12          /* C */
    mov     48(%rbp), %r13          /* D */
    mov     0(%rsp), %rax
    mov     %rax, %r14              /* nl: columns of F / stride of D */
    mov     8(%rsp), %rax
    mov     %rax, %r15              /* nm: k loop count / stride of C */
    mov     16(%rsp), %rax
    mov     %rax, %r9               /* row count = nj */
    MATMUL  %rbx, %r12, %r13, %r9

    /* ---------------- G = E (ni x nj) * F (nj x nl) ----------------
     * acc = G,  src = E (row stride nj),  right = F (row stride nl) */
    mov     24(%rsp), %rax
    mov     %rax, %rbx              /* E (left operand) */
    mov     32(%rbp), %r12          /* F (right operand) */
    mov     56(%rbp), %r13          /* G base (accumulator) */
    mov     0(%rsp), %rax
    mov     %rax, %r14              /* nl: columns of G / stride of F */
    mov     16(%rsp), %rax
    mov     %rax, %r15              /* nj: k loop count / stride of E */
    mov     %rdi, %r9               /* row count = ni */
    MATMUL  %r13, %rbx, %r12, %r9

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
