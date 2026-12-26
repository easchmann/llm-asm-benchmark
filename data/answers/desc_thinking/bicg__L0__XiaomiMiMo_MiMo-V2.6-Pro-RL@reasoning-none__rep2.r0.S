/*
 * bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * Arguments (System V):
 *   rdi = m
 *   rsi = n
 *   rdx = A
 *   rcx = s
 *   r8  = q
 *   r9  = p
 *   24(%rsp) = r (7th arg: at entry rsp -> 8 for retaddr; saved regs push rsp down)
 */

.globl bicg
.text
bicg:
    /* Save callee-saved registers used */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Reload 7th arg (r pointer) after pushes: 8*6 = 48 bytes pushed, so
       original 8(%rsp)=7th arg is now at 48+8 = 56(%rsp). BUT the retaddr
       was at 0(%rsp) before pushes; after pushes, retaddr at 48(%rsp).
       7th arg was at 8(%rsp) before pushes -> now at 56(%rsp). */
    movq    56(%rsp), %r15      /* r pointer */

    /* Set up registers for inner loop */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %rbx          /* s */
    movq    %r8,  %rbp          /* q */
    /* r9 = p (unchanged) */

    /* ---- Zero out s[0..m-1] ---- */
    xorq    %rax, %rax          /* i = 0 */
    cmpq    %r12, %rax
    jge     .after_zero_s
.zero_s_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    /* write 4 doubles at a time */
    movq    %r12, %rdx
    subq    %rax, %rdx          /* remaining = m - i */
    cmpq    $4, %rdx
    jl      .zero_s_scalar
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .zero_s_loop

.zero_s_scalar:
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .zero_s_scalar

.after_zero_s:
    /* ---- Main loop over rows ---- */
    xorq    %rdi, %rdi          /* i = 0 (row index) */
    cmpq    %r13, %rdi
    jge     .done

.row_loop:
    /* Compute base addresses */
    /* row_bv = A + i*m*8  (A pointer stored in rdx, so rdx is base) */
    movq    %r14, %rdx          /* reload A base */
    movq    %r13, %r8           /* reload n to allow rdx clobbering in inner */
    movq    %rdi, %rsi          /* i */
    imulq   %r12, %rsi          /* i * m */
    leaq    (%rdx,%rsi,8), %rdx /* row_bv = &A[i*m] */

    /* Load r[i] */
    movsd   (%r15,%rdi,8), %xmm1   /* r_i */

    /* Broadcast r[i] to all lanes of xmm1 */
    unpcklps %xmm1, %xmm1
    unpcklps %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  /* ymm1 = r_i broadcast 4x */

    vxorpd  %ymm2, %ymm2, %ymm2          /* ymm2 = q_acc (s[j] update acc) */
    vxorpd  %ymm12, %ymm12, %ymm12       /* ymm12 = row_vd_acc (q[i] acc) */

    /* j loop vectorized */
    xorq    %rsi, %rsi                   /* j = 0 */
    movq    %r12, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .j_scalar_loop

.j_vec_loop:
    /* Load A[i*m+j .. j+3] */
    vmovupd (%rdx,%rsi,8), %ymm0          /* ymm0 = A row vector */
    vmovupd (%rbx,%rsi,8), %ymm3          /* ymm3 = s[j..j+3] */
    vmovupd (%r9,%rsi,8), %ymm4          /* ymm4 = p[j..j+3] */

    /* s[j] += r_i * A[i,j] */
    vmulpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx,%rsi,8)

    /* row_vd_acc += A[i,j] * p[j] */
    vmulpd  %ymm0, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm12, %ymm12

    addq    $4, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .j_vec_loop

    /* Reduce ymm12 to scalar */
    vextractf128 $1, %ymm12, %xmm7
    vaddpd  %xmm7, %xmm12, %xmm12
    vunpcklpd %xmm12, %xmm12, %xmm7
    vaddsd  %xmm7, %xmm12, %xmm12
    /* xmm12 now holds partial row_vd_acc from vector part */

    /* tail scalar loop */
    cmpq    %r12, %rsi
    jge     .row_end

.j_scalar_loop:
    /* load A[i,j] */
    movsd   (%rdx,%rsi,8), %xmm0
    /* load s[j] */
    movsd   (%rbx,%rsi,8), %xmm3
    /* load p[j] */
    movsd   (%r9,%rsi,8), %xmm4

    /* s[j] += r_i * A[i,j] */
    mulsd   %xmm1, %xmm0        /* xmm0 = r_i * A[i,j] */
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rbx,%rsi,8)

    /* row_vd_acc += A[i,j] * p[j] */
    mulsd   %xmm4, %xmm0        /* reuse: actually A*p -- but careful: xmm0 has r*A now! */
    /* Need A[i,j] again for p multiply: reload or use saved */
    /* Since clobbered, reload A[i,j]: */
    movsd   (%rdx,%rsi,8), %xmm2
    movsd   (%r9,%rsi,8), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm12

    incq    %rsi
    cmpq    %r12, %rsi
    jl      .j_scalar_loop

.row_end:
    /* store row_vd_acc -> q[i] */
    movsd   %xmm12, (%rbp,%rdi,8)

    /* next row */
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .row_loop

.done:
    /* restore */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
