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
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    /* Register homes:
     *   rbx  = m
     *   r12  = n
     *   rbp  = B base pointer
     *   r10  = A base pointer
     *   r13  = i loop counter
     *   r14  = pointer to row i of B
     *   r15  = walking pointer into A column i
     *   r9   = 8*m (byte stride between rows of A)
     *   r11  = 8*n (byte stride between rows of B)
     */
    mov     rbx, rdi
    mov     r12, rsi
    mov     rbp, rcx
    mov     r10, rdx

    lea     r9,  [rbx*8]          /* r9  = 8*m */
    lea     r11, [r12*8]          /* r11 = 8*n */

    /* alpha broadcasts */
    vbroadcastsd ymm5, xmm0       /* 4-lane broadcast of alpha */
    vmovddup     xmm6, xmm0       /* 2-lane broadcast of alpha */
    /* xmm0 is kept as the scalar alpha for the 1-element tails */

    /* ============================================================
     * Phase 1: scale every element of B by alpha (flat pass).
     * ============================================================ */
    mov     rcx, rbx
    imul    rcx, r12              /* rcx = m*n (64-bit, no wrap) */
    mov     rax, rbp              /* walking pointer */
    jmp     .Lscale_check
.Lscale_block:
    vmovupd ymm1, [rax]
    vmulpd  ymm1, ymm1, ymm5
    vmovupd [rax], ymm1
    add     rax, 32
    sub     rcx, 4
.Lscale_check:
    cmp     rcx, 4
    jae     .Lscale_block

    /* remainder = m*n mod 4 */
    cmp     rcx, 2
    jb      .Lscale_scalar
    movupd  xmm1, [rax]
    vmulpd  xmm1, xmm1, xmm6
    movupd  [rax], xmm1
    add     rax, 16
    sub     rcx, 2
.Lscale_scalar:
    cmp     rcx, 1
    jne     .Lscale_done
    movsd   xmm1, [rax]
    mulsd   xmm1, xmm0
    movsd   [rax], xmm1
.Lscale_done:

    /* ============================================================
     * Phase 2: B(i,:) += A(k,i) * B(k,:)  for k = i+1 .. m-1,
     * with i ascending so source rows are always still the
     * (already alpha-scaled) originals.
     * ============================================================ */
    xor     r13d, r13d            /* i = 0 */
    jmp     .Li_check

.Li_body:
    /* r14 = B_base + i * (8*n)  : first address of row i */
    mov     rax, r13
    imul    rax, r11
    lea     r14, [rbp + rax]

    /* r15 = A + (i+1)*r9 + i*8  : A(i+1, i) in bytes */
    mov     rax, r13
    imul    rax, r9
    lea     rax, [rax + r13*8]
    add     rax, r9
    lea     r15, [r10 + rax]

    lea     rsi, [r13 + 1]        /* k = i+1 */
    jmp     .Lk_check

.Lk_body:
    /* a = A(k,i), broadcast it */
    vbroadcastsd ymm0, [r15]      /* 4-lane broadcast */
    vmovddup     xmm8, [r15]      /* 2-lane broadcast for the pair tail */

    add     r15, r9               /* next A(k+1, i) */

    /* rdx = B_base + k * (8*n) : source row k */
    mov     rax, rsi
    imul    rax, r11
    lea     rdx, [rbp + rax]

    mov     rdi, rdx              /* rdi: walking source pointer */
    mov     r8,  r14              /* r8 : walking dest pointer   */

    /* --- 4-wide block loop over j --- */
    mov     rcx, r12
    shr     rcx, 2                /* note: shr sets ZF */
    jz      .Lpair
.Lj_block:
    vmovupd ymm1, [rdi]
    vmulpd  ymm1, ymm1, ymm0
    vaddpd  ymm1, ymm1, [r8]
    vmovupd [r8], ymm1
    add     rdi, 32
    add     r8,  32
    dec     rcx
    jnz     .Lj_block

.Lpair:
    /* --- 2-wide pair tail, remainder n & 3 --- */
    mov     rcx, r12
    and     rcx, 3
    cmp     rcx, 2
    jb      .Lscalar
    movupd  xmm1, [rdi]
    vmulpd  xmm1, xmm1, xmm8
    vaddpd  xmm1, xmm1, [r8]
    movupd  [r8], xmm1
    add     rdi, 16
    add     r8,  16
    sub     rcx, 2

.Lscalar:
    /* --- scalar tail, remainder n & 1 --- */
    cmp     rcx, 1
    jne     .Lj_done
    movsd   xmm2, [rdi]
    vmulsd  xmm2, xmm2, xmm8
    vaddsd  xmm2, xmm2, [r8]
    vmovsd  [r8], xmm2

.Lj_done:
    add     rsi, 1
.Lk_check:
    cmp     rsi, rbx
    jb      .Lk_body

    add     r13, 1
.Li_check:
    cmp     r13, rbx
    jb      .Li_body

    /* ============================================================ */
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
