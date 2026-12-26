/* x86-64 AT&T syntax implementation of:
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV calling convention:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8  = b,  r9  = x,  work is 7th arg on stack at 8(%rsp) on entry.
 *
 * Register usage for the whole function body:
 *   rdi = nx            rsi = ny            rdx = nz
 *   rcx = iters (loop counter)
 *   r9  = x pointer
 *   r10 = r-array pointer (work + 0)
 *   rbx = n = nx*ny*nz
 *   rbp = stride_i_bytes = ny*nz*8
 *   r12 = stride_j_bytes = nz*8
 *   r8  = b pointer (only needed until initial residual is formed)
 *
 * p-array is at work + n*8, q-array is at work + 2*n*8; their addresses
 * are (re)computed with a couple of lea instructions whenever needed.
 *
 * xmm15 holds the constant 6.0 for the whole function.
 * xmm8  = rr (persistent across main loop)
 * xmm9  = p.q      xmm10 = alpha      xmm11 = rr_new      xmm12 = beta
 */

    .text

/* ---- stencil: DST = A(SRC) --------------------------------------- */
.macro STENCIL SRC, DST
    mov     \SRC, %r15
    mov     \DST, %rax
    mov     %rdi, %r11
.Lstn_i_\@:
    mov     %rsi, %r13
.Lstn_j_\@:
    mov     %rdx, %r14
.Lstn_k_\@:
    movsd   (%r15), %xmm0
    mulsd   %xmm15, %xmm0

    cmp     %rdx, %r14
    je      .Lstn_skip_km_\@
    movsd   -8(%r15), %xmm1
    subsd   %xmm1, %xmm0
.Lstn_skip_km_\@:

    cmp     $1, %r14
    je      .Lstn_skip_kp_\@
    movsd   8(%r15), %xmm1
    subsd   %xmm1, %xmm0
.Lstn_skip_kp_\@:

    cmp     %rsi, %r13
    je      .Lstn_skip_jm_\@
    neg     %r12
    movsd   (%r15,%r12,1), %xmm1
    neg     %r12
    subsd   %xmm1, %xmm0
.Lstn_skip_jm_\@:

    cmp     $1, %r13
    je      .Lstn_skip_jp_\@
    movsd   (%r15,%r12,1), %xmm1
    subsd   %xmm1, %xmm0
.Lstn_skip_jp_\@:

    cmp     %rdi, %r11
    je      .Lstn_skip_im_\@
    neg     %rbp
    movsd   (%r15,%rbp,1), %xmm1
    neg     %rbp
    subsd   %xmm1, %xmm0
.Lstn_skip_im_\@:

    cmp     $1, %r11
    je      .Lstn_skip_ip_\@
    movsd   (%r15,%rbp,1), %xmm1
    subsd   %xmm1, %xmm0
.Lstn_skip_ip_\@:

    movsd   %xmm0, (%rax)

    add     $8, %r15
    add     $8, %rax
    dec     %r14
    jnz     .Lstn_k_\@

    dec     %r13
    jnz     .Lstn_j_\@

    dec     %r11
    jnz     .Lstn_i_\@
.endm

/* ---- dot product: result (sum A[i]*B[i]) left in xmm0 ------------- */
.macro DOT A, B
    mov     \A, %r13
    mov     \B, %r14
    mov     %rbx, %r11
    xorps   %xmm0, %xmm0
.Ldot_\@:
    test    %r11, %r11
    jz      .Ldot_done_\@
    movsd   (%r13), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %r13
    add     $8, %r14
    dec     %r11
    jmp     .Ldot_\@
.Ldot_done_\@:
.endm

/* ---- X[i] += ALPHA*Y[i] -------------------------------------------- */
.macro AXPY_ADD X, Y, ALPHAXMM
    mov     \Y, %r14
    mov     \X, %r13
    mov     %rbx, %r11
.Laxadd_\@:
    test    %r11, %r11
    jz      .Laxadd_done_\@
    movsd   (%r14), %xmm1
    mulsd   \ALPHAXMM, %xmm1
    movsd   (%r13), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13)
    add     $8, %r13
    add     $8, %r14
    dec     %r11
    jmp     .Laxadd_\@
.Laxadd_done_\@:
.endm

/* ---- X[i] -= ALPHA*Y[i] -------------------------------------------- */
.macro AXPY_SUB X, Y, ALPHAXMM
    mov     \Y, %r14
    mov     \X, %r13
    mov     %rbx, %r11
.Laxsub_\@:
    test    %r11, %r11
    jz      .Laxsub_done_\@
    movsd   (%r14), %xmm1
    mulsd   \ALPHAXMM, %xmm1
    movsd   (%r13), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13)
    add     $8, %r13
    add     $8, %r14
    dec     %r11
    jmp     .Laxsub_\@
.Laxsub_done_\@:
.endm

/* ---- P[i] = R[i] + BETA*P[i] ---------------------------------------- */
.macro COMBINE P, R, BETAXMM
    mov     \R, %r14
    mov     \P, %r13
    mov     %rbx, %r11
.Lcomb_\@:
    test    %r11, %r11
    jz      .Lcomb_done_\@
    movsd   (%r13), %xmm1
    mulsd   \BETAXMM, %xmm1
    movsd   (%r14), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13)
    add     $8, %r13
    add     $8, %r14
    dec     %r11
    jmp     .Lcomb_\@
.Lcomb_done_\@:
.endm

/* ---- DST[i] = SRC[i] ------------------------------------------------- */
.macro COPY DST, SRC
    mov     \SRC, %r15
    mov     \DST, %r14
    mov     %rbx, %r11
.Lcopy_\@:
    test    %r11, %r11
    jz      .Lcopy_done_\@
    movsd   (%r15), %xmm1
    movsd   %xmm1, (%r14)
    add     $8, %r14
    add     $8, %r15
    dec     %r11
    jmp     .Lcopy_\@
.Lcopy_done_\@:
.endm

/* ---- R[i] = B[i] - R[i] ----------------------------------------------- */
.macro SUBFROM B, R
    mov     \R, %r14
    mov     \B, %r13
    mov     %rbx, %r11
.Lsubf_\@:
    test    %r11, %r11
    jz      .Lsubf_done_\@
    movsd   (%r13), %xmm1
    movsd   (%r14), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14)
    add     $8, %r13
    add     $8, %r14
    dec     %r11
    jmp     .Lsubf_\@
.Lsubf_done_\@:
.endm

    .globl cg
    .type cg,@function
cg:
    mov     8(%rsp), %r10          /* work pointer (7th arg) */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* n = nx*ny*nz */
    mov     %rdi, %rbx
    imul    %rsi, %rbx
    imul    %rdx, %rbx

    /* stride_i_bytes = ny*nz*8 */
    mov     %rsi, %rbp
    imul    %rdx, %rbp
    shl     $3, %rbp

    /* stride_j_bytes = nz*8 */
    mov     %rdx, %r12
    shl     $3, %r12

    /* xmm15 = 6.0 */
    mov     $6, %eax
    cvtsi2sd %eax, %xmm15

    /* r = b - A(x) : first compute A(x) into r-array (r10), then subtract from b */
    STENCIL %r9, %r10
    SUBFROM %r8, %r10

    /* p = r */
    mov     %rbx, %rax
    shl     $3, %rax
    lea     (%r10,%rax,1), %r13
    COPY    %r13, %r10

    /* rr = r.r */
    DOT     %r10, %r10
    movsd   %xmm0, %xmm8

    test    %rcx, %rcx
    jz      .Lskip_main

.Lmainloop:
    /* q = A(p) */
    mov     %rbx, %rax
    shl     $3, %rax
    lea     (%r10,%rax,1), %r13     /* p_ptr */
    lea     (%r13,%rax,1), %r14     /* q_ptr */
    STENCIL %r13, %r14

    /* pq = p.q */
    mov     %rbx, %rax
    shl     $3, %rax
    lea     (%r10,%rax,1), %r13
    lea     (%r13,%rax,1), %r14
    DOT     %r13, %r14
    movsd   %xmm0, %xmm9

    /* alpha = rr / pq */
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10

    /* x += alpha*p */
    mov     %rbx, %rax
    shl     $3, %rax
    lea     (%r10,%rax,1), %r13     /* p_ptr */
    AXPY_ADD %r9, %r13, %xmm10

    /* r -= alpha*q */
    mov     %rbx, %rax
    shl     $3, %rax
    lea     (%r10,%rax,1), %r13
    lea     (%r13,%rax,1), %r14     /* q_ptr */
    AXPY_SUB %r10, %r14, %xmm10

    /* rr_new = r.r */
    DOT     %r10, %r10
    movsd   %xmm0, %xmm11

    /* beta = rr_new / rr */
    movsd   %xmm11, %xmm12
    divsd   %xmm8, %xmm12

    /* p = r + beta*p */
    mov     %rbx, %rax
    shl     $3, %rax
    lea     (%r10,%rax,1), %r13     /* p_ptr */
    COMBINE %r13, %r10, %xmm12

    /* rr = rr_new */
    movsd   %xmm11, %xmm8

    dec     %rcx
    jnz     .Lmainloop

.Lskip_main:
    movsd   %xmm8, %xmm0

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cg, . - cg
