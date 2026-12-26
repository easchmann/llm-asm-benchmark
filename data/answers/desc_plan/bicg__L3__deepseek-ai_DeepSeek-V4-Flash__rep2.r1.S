.text
    .globl  bicg
    .type   bicg, @function

/* void bicg(long m, long n, const double *A, double *s,
            double *q, const double *p, const double *r) */

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10              /* will hold r pointer after load */

    movq    %rdi, %rbx        /* m */
    movq    %rsi, %rbp        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* s */
    movq    %r8,  %r14        /* q */
    movq    %r9,  %r15        /* p */
    movq    64(%rsp), %r10    /* r (7th arg on stack) */

    /* ---------- Phase 1: s = A^T * r ---------- */
    xorq    %rax, %rax        /* i = 0 */

.L_s_outer:
    cmpq    %rbx, %rax        /* i < m ? */
    jge     .L_s_done

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */

    /* row_ptr = A + i*8 (points to A[0*m + i]) */
    leaq    (%r12,%rax,8), %r11
    movq    %r10, %rcx        /* r_ptr = r (base) */

    /* inner j loop, 4 at a time */
    xorq    %rdx, %rdx        /* j = 0 */
    movq    %rbp, %r9         /* n */
    shrq    $2, %r9           /* n/4 */
    jz      .L_s_tail_prepare

    /* Precompute row stride in bytes: m*8 */
    movq    %rbx, %r8
    shlq    $3, %r8           /* r8 = m*8 */

.L_s_vec:
    vmovupd (%r11), %ymm1       /* A[j*m + i ... +3] */
    vmovupd (%rcx), %ymm2       /* r[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    %r8, %r11          /* advance row_ptr by m*8 to next row */
    addq    $32, %rcx          /* advance r_ptr */
    addq    $4, %rdx
    decq    %r9
    jnz     .L_s_vec

.L_s_tail_prepare:
    movq    %rbp, %r9
    andq    $3, %r9            /* remainder */
    jz      .L_s_reduce

    /* Precompute row stride in bytes if not already done */
    movq    %rbx, %r8
    shlq    $3, %r8

.L_s_tail:
    movsd   (%r11), %xmm1      /* A[j*m + i] */
    movsd   (%rcx), %xmm2      /* r[j] */
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    %r8, %r11          /* next row, same column */
    addq    $8, %rcx
    addq    $1, %rdx
    decq    %r9
    jnz     .L_s_tail

.L_s_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)

    incq    %rax
    jmp     .L_s_outer

.L_s_done:

    /* ---------- Phase 2: q = A * p ---------- */
    xorq    %rax, %rax        /* i = 0 */

.L_q_outer:
    cmpq    %rbp, %rax        /* i < n ? */
    jge     .L_q_done

    vxorpd  %ymm0, %ymm0, %ymm0

    /* row_ptr = A + i*m*8 */
    movq    %rax, %r11        /* i */
    imulq   %rbx, %r11        /* i*m */
    leaq    (%r12,%r11,8), %r11

    xorq    %rdx, %rdx        /* j = 0 */
    movq    %rbx, %r9
    shrq    $2, %r9           /* m/4 */
    jz      .L_q_tail_prepare

    movq    %r15, %rcx        /* p pointer */

.L_q_vec:
    vmovupd (%r11), %ymm1     /* A[i*m + j ... +3] */
    vmovupd (%rcx), %ymm2     /* p[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r11
    addq    $32, %rcx
    addq    $4, %rdx
    decq    %r9
    jnz     .L_q_vec

.L_q_tail_prepare:
    movq    %rbx, %r9
    andq    $3, %r9
    jz      .L_q_reduce

.L_q_tail:
    movsd   (%r11), %xmm1     /* A[i*m + j] */
    movsd   (%r15,%rdx,8), %xmm2 /* p[j] */
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r11
    addq    $1, %rdx
    decq    %r9
    jnz     .L_q_tail

.L_q_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)

    incq    %rax
    jmp     .L_q_outer

.L_q_done:

    /* restore and return */
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   bicg, .-bicg
