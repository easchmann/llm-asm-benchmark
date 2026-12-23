/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes B = alpha * A^T * B, where A is m x m unit lower triangular
 * (strictly lower part only is read) and B is m x n, both row-major.
 *
 * GNU as, AT&T syntax, System V x86-64.  SSE2/AVX/AVX2 only, no AVX-512.
 */

.text
.globl trmm
.type trmm, @function
trmm:
    /* Args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Register homes:
     *   %rbx  = m
     *   %r12  = n
     *   %rbp  = B base pointer
     *   %r10  = A base pointer
     *   %r13  = i loop counter
     *   %r14  = pointer to row i of B
     *   %r15  = walking pointer into A column i
     *   %r9   = 8*m (byte stride between rows of A)
     *   %r11  = 8*n (byte stride between rows of B)
     */
    mov     %rdi, %rbx
    mov     %rsi, %r12
    mov     %rcx, %rbp
    mov     %rdx, %r10

    imul    $8, %rdi, %r9        /* r9  = 8*m */
    imul    $8, %rsi, %r11       /* r11 = 8*n */

    /* alpha broadcasts */
    vbroadcastsd %xmm0, %ymm5    /* 4-lane broadcast of alpha */
    vmovddup     %xmm0, %xmm6    /* 2-lane broadcast of alpha */
    /* xmm0 is kept as the scalar alpha for the 1-element tails */

    /* ============================================================
     * Phase 1: scale every element of B by alpha (flat pass).
     * ============================================================ */
    mov     %rbx, %rcx
    imul    %r12, %rcx           /* rcx = m*n (64-bit, no wrap) */
    mov     %rbp, %rax           /* walking pointer */
    jmp     .Lscale_check
.Lscale_block:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    add     $32, %rax
    sub     $4, %rcx
.Lscale_check:
    cmp     $4, %rcx
    jae     .Lscale_block

    /* remainder = m*n mod 4 */
    cmp     $2, %rcx
    jb      .Lscale_scalar
    movupd  (%rax), %xmm1
    vmulpd  %xmm6, %xmm1, %xmm1
    movupd  %xmm1, (%rax)
    add     $16, %rax
    sub     $2, %rcx
.Lscale_scalar:
    cmp     $1, %rcx
    jne     .Lscale_done
    movsd   (%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
.Lscale_done:

    /* ============================================================
     * Phase 2: B(i,:) += A(k,i) * B(k,:)  for k = i+1 .. m-1,
     * with i ascending so source rows are always still the
     * (already alpha-scaled) originals.
     * ============================================================ */
    xor     %r13d, %r13d         /* i = 0 */
    jmp     .Li_check

.Li_body:
    /* r14 = B_base + i * (8*n) : first address of row i */
    mov     %r13, %rax
    imul    %r11, %rax
    lea     (%rbp,%rax,1), %r14

    /* r15 = A + (i+1)*r9 + i*8 : A(i+1, i) in bytes */
    mov     %r13, %rax
    imul    %r9, %rax
    lea     (%rax,%r13,8), %rax
    add     %r9, %rax
    lea     (%r10,%rax,1), %r15

    lea     1(%r13), %rsi        /* k = i+1 */
    jmp     .Lk_check

.Lk_body:
    /* a = A(k,i), broadcast it */
    vbroadcastsd (%r15), %ymm0   /* 4-lane broadcast */
    vmovddup     (%r15), %xmm8   /* 2-lane broadcast for the pair tail */

    add     %r9, %r15            /* next A(k+1, i) */

    /* rdx = B_base + k * (8*n) : source row k */
    mov     %rsi, %rax
    imul    %r11, %rax
    lea     (%rbp,%rax,1), %rdx

    mov     %rdx, %rdi           /* rdi: walking source pointer */
    mov     %r14, %r8            /* r8 : walking dest pointer   */

    /* --- 4-wide block loop over j --- */
    mov     %r12, %rcx
    shr     $2, %rcx             /* note: shr sets ZF */
    jz      .Lpair
.Lj_block:
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    add     $32, %rdi
    add     $32, %r8
    dec     %rcx
    jnz     .Lj_block

.Lpair:
    /* --- 2-wide pair tail, remainder n & 3 --- */
    mov     %r12, %rcx
    and     $3, %rcx
    cmp     $2, %rcx
    jb      .Lscalar
    movupd  (%rdi), %xmm1
    vmulpd  %xmm8, %xmm1, %xmm1
    vaddpd  (%r8), %xmm1, %xmm1
    movupd  %xmm1, (%r8)
    add     $16, %rdi
    add     $16, %r8
    sub     $2, %rcx

.Lscalar:
    /* --- scalar tail, remainder n & 1 --- */
    cmp     $1, %rcx
    jne     .Lj_done
    movsd   (%rdi), %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)

.Lj_done:
    add     $1, %rsi
.Lk_check:
    cmp     %rbx, %rsi
    jb      .Lk_body

    add     $1, %r13
.Li_check:
    cmp     %rbx, %r13
    jb      .Li_body

    /* ============================================================ */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
