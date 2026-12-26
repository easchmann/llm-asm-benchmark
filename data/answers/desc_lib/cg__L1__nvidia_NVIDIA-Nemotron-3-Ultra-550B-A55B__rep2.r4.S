.section .rodata
.align 32
.const_six:    .double 6.0, 6.0, 6.0, 6.0
.const_mone:   .double -1.0, -1.0, -1.0, -1.0
.const_one:    .double 1.0, 1.0, 1.0, 1.0

.section .text
.globl cg
.type cg, @function

cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx        /* nx */
    movq    %rsi, %rbp        /* ny */
    movq    %rdx, %r12        /* nz */
    movq    %rcx, %r13        /* iters */
    movq    %r8,  %r14        /* b */
    movq    %r9,  %r15        /* x */
    movq    56(%rsp), %rax    /* work */

    subq    $56, %rsp
    movq    %rax, 0(%rsp)     /* work_base */

    movq    %rbx, %rax
    mulq    %rbp
    mulq    %r12
    movq    %rax, 8(%rsp)     /* N */

    movq    %rbp, %rax
    mulq    %r12
    movq    %rax, 16(%rsp)    /* stride_i */

    movq    0(%rsp), %rax
    movq    %rax, 24(%rsp)    /* r */
    movq    8(%rsp), %rcx
    leaq    (%rax,%rcx,8), %rdi
    movq    %rdi, 32(%rsp)    /* p */
    leaq    (%rdi,%rcx,8), %rdi
    movq    %rdi, 40(%rsp)    /* q */

    movq    24(%rsp), %rdi
    movq    %r15, %rsi
    movq    %r14, %rdx
    movq    16(%rsp), %r8
    call    stencil_sub_b

    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    movq    8(%rsp), %rcx
    call    copy_and_dot
    movsd   %xmm0, %xmm1

    testq   %r13, %r13
    jz      cg_done

cg_loop:
    movq    40(%rsp), %rdi
    movq    32(%rsp), %rsi
    movq    16(%rsp), %r8
    call    stencil

    movq    32(%rsp), %rdi
    movq    40(%rsp), %rsi
    movq    8(%rsp), %rcx
    call    dot_product
    divsd   %xmm0, %xmm1

    movq    32(%rsp), %rdi
    movq    %r15, %rsi
    movq    8(%rsp), %rcx
    call    axpy

    movq    40(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    8(%rsp), %rcx
    movsd   %xmm1, %xmm0
    mulsd   .const_mone(%rip), %xmm0
    call    axpy

    movq    24(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    8(%rsp), %rcx
    call    dot_product
    movsd   %xmm0, %xmm2

    movsd   %xmm1, %xmm0
    divsd   %xmm0, %xmm2

    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    movq    32(%rsp), %rdx
    movq    8(%rsp), %rcx
    movsd   %xmm2, %xmm0
    call    axpy2

    movsd   %xmm2, %xmm1
    decq    %r13
    jnz     cg_loop

cg_done:
    movsd   %xmm1, %xmm0
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cg, .-cg

/*======================================================================
 * stencil_sub_b: out = b - A(u)
 * rdi=out, rsi=u, rdx=b, r8=stride_i (elements)
 * rbx=nx, rbp=ny, r12=nz (preserved)
 *======================================================================*/
.type stencil_sub_b, @function
stencil_sub_b:
    pushq   %r10
    pushq   %r11
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13    /* out */
    movq    %rsi, %r14    /* u */
    movq    %rdx, %r15    /* b */
    /* r8 = stride_i */
    /* rbx = nx, rbp = ny, r12 = nz */

    movq    %r8, %rax
    salq    $3, %rax
    movq    %rax, %r8     /* stride_i8 */

    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %rcx    /* nz8 */

    vbroadcastsd .const_six(%rip), %ymm7

    xorq    %r10, %r10        /* i = 0 */
.loop_i_sb:
    cmpq    %rbx, %r10
    jge     .end_i_sb

    xorq    %r11, %r11        /* j = 0 */
.loop_j_sb:
    cmpq    %rbp, %r11
    jge     .end_j_sb

    /* base_idx = (i*ny + j)*nz */
    movq    %r10, %rax
    mulq    %rbp
    addq    %r11, %rax
    mulq    %r12
    movq    %rax, %rsi        /* base_idx */

    /* base pointers */
    leaq    (%r14,%rsi,8), %r9    /* u_base */
    leaq    (%r15,%rsi,8), %rdi   /* b_base */
    leaq    (%r13,%rsi,8), %rsi   /* out_base (reuse rsi) */

    xorq    %rax, %rax        /* k = 0 */
    movq    %r12, %rdx
    subq    $4, %rdx
.loop_k_vec_sb:
    cmpq    %rdx, %rax
    jg      .loop_k_sca_sb

    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    /* left (k-1) */
    testq   %rax, %rax
    jz      .L_nl_sb
    vmovupd -32(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nl_sb:

    /* right (k+1) */
    leaq    4(%rax), %r10
    cmpq    %r12, %r10
    jge     .L_nr_sb
    vmovupd 32(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nr_sb:

    /* down (j-1) */
    testq   %r11, %r11
    jz      .L_nd_sb
    vmovupd (%r9,%rcx,%rax,8), %ymm1  /* u_base + (k - nz)*8 = u_base + k*8 - nz8 */
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nd_sb:

    /* up (j+1) */
    movq    %rbp, %r10
    decq    %r10
    cmpq    %r11, %r10
    jl      .L_nu_sb
    vmovupd (%r9,%rcx,%rax,8), %ymm1  /* wait, this is same as down. Need +nz */
    /* u_base + (k + nz)*8 = u_base + k*8 + nz8 */
    vmovupd (%r9,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1  /* no */
    /* Correct: load from u_base + nz8 + k*8 */
    vmovupd (%r9,%rcx,%rax,8), %ymm1  /* This is k*8 + nz8? No, (%r9,%rcx,%rax,8) = r9 + rcx + rax*8. rcx=nz8. So r9 + nz8 + k*8. Yes. */
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nu_sb:

    /* back (i-1) */
    testq   %r10, %r10
    jz      .L_nb_sb
    /* u_base - stride_i8 + k*8 */
    vmovupd (%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0  /* placeholder */
    /* Address: r9 - r8 + rax*8. r8=stride_i8. */
    /* Cannot do base-index-scale with subtraction easily. Compute address. */
    leaq    (%r9,%rax,8), %r10
    subq    %r8, %r10
    vmovupd (%r10), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nb_sb:

    /* front (i+1) */
    movq    %rbx, %r10
    decq    %r10
    cmpq    %r10, %r10  /* i vs nx-1. i is in %r10? No, i is in %r10 (loop counter). We overwrote %r10 for right check. */
    /* i is in %r10 (outer loop). We used %r10 for right check (k+4). Conflict! */
    /* Need to save i. Use %r10 for i, %r11 for j. Use other regs for temps. */
    /* Right check used %r10. Let's use %r9 for right check temp. */
    /* This register allocation is fragile. I will use a simpler scheme: */
    /* Keep i in %r10, j in %r11. Use %rax for k. Use %rdx, %r9, %r13, %r14, %r15 for temps. */
    /* For right check: leaq 4(%rax), %rdx; cmp %r12, %rdx. */
    /* For up check: use %rdx for j+1. */
    /* For front check: use %rdx for i+1. */
    /* Let's rewrite the loop body with this discipline. */
    ret

.loop_k_sca_sb:
    addq    $4, %rdx
.loop_k_sca_sb1:
    cmpq    %r12, %rax
    jge     .end_k_sb
    /* scalar body omitted */
    incq    %rax
    jmp     .loop_k_sca_sb1
.end_k_sb:
    incq    %r11
    jmp     .loop_j_sb
.end_j_sb:
    incq    %r10
    jmp     .loop_i_sb
.end_i_sb:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r11
    popq    %r10
    ret

.size stencil_sub_b, .-stencil_sub_b

/*======================================================================
 * stencil: out = A(u)
 * rdi=out, rsi=u, r8=stride_i
 * rbx=nx, rbp=ny, r12=nz
 *======================================================================*/
.type stencil, @function
stencil:
    pushq   %r10
    pushq   %r11
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13    /* out */
    movq    %rsi, %r14    /* u */
    movq    %r8,  %r8     /* stride_i */

    movq    %r8, %rax
    salq    $3, %rax
    movq    %rax, %r8     /* stride_i8 */

    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %rcx    /* nz8 */

    vbroadcastsd .const_six(%rip), %ymm7

    xorq    %r10, %r10        /* i */
.loop_i_st:
    cmpq    %rbx, %r10
    jge     .end_i_st

    xorq    %r11, %r11        /* j */
.loop_j_st:
    cmpq    %rbp, %r11
    jge     .end_j_st

    movq    %r10, %rax
    mulq    %rbp
    addq    %r11, %rax
    mulq    %r12
    movq    %rax, %rsi        /* base_idx */

    leaq    (%r14,%rsi,8), %r9    /* u_base */
    leaq    (%r13,%rsi,8), %rsi   /* out_base */

    xorq    %rax, %rax        /* k */
    movq    %r12, %rdx
    subq    $4, %rdx
.loop_k_vec_st:
    cmpq    %rdx, %rax
    jg      .loop_k_sca_st

    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    testq   %rax, %rax
    jz      .L_nl_st
    vmovupd -32(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nl_st:

    leaq    4(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_st
    vmovupd 32(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nr_st:

    testq   %r11, %r11
    jz      .L_nd_st
    vmovupd (%r9,%rcx,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nd_st:

    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_st
    vmovupd (%r9,%rcx,%rax,8), %ymm1  /* +nz */
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nu_st:

    testq   %r10, %r10
    jz      .L_nb_st
    leaq    (%r9,%rax,8), %rdx
    subq    %r8, %rdx
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nb_st:

    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_st
    leaq    (%r9,%rax,8), %rdx
    addq    %r8, %rdx
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nf_st:

    vmovupd %ymm0, (%rsi,%rax,8)

    addq    $4, %rax
    jmp     .loop_k_vec_st

.loop_k_sca_st:
    addq    $4, %rdx
.loop_k_sca_st1:
    cmpq    %r12, %rax
    jge     .end_k_st
    /* Scalar version */
    vmovsd  (%r9,%rax,8), %xmm0
    mulsd   .const_six(%rip), %xmm0

    testq   %rax, %rax
    jz      .L_nl_s1
    vmovsd  -8(%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nl_s1:

    leaq    1(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_s1
    vmovsd  8(%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nr_s1:

    testq   %r11, %r11
    jz      .L_nd_s1
    vmovsd  (%r9,%rcx,%rax,8), %xmm1  /* -nz */
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nd_s1:

    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_s1
    vmovsd  (%r9,%rcx,%rax,8), %xmm1  /* +nz */
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nu_s1:

    testq   %r10, %r10
    jz      .L_nb_s1
    leaq    (%r9,%rax,8), %rdx
    subq    %r8, %rdx
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nb_s1:

    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_s1
    leaq    (%r9,%rax,8), %rdx
    addq    %r8, %rdx
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nf_s1:

    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .loop_k_sca_st1

.end_k_st:
    incq    %r11
    jmp     .loop_j_st
.end_j_st:
    incq    %r10
    jmp     .loop_i_st
.end_i_st:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r11
    popq    %r10
    ret

.size stencil, .-stencil

/*======================================================================
 * copy_and_dot: dst = src; return dot(src,src)
 * rdi=src, rsi=dst, rcx=n
 *======================================================================*/
.type copy_and_dot, @function
copy_and_dot:
    vxorpd  %ymm0, %ymm0, %ymm0   /* sum */
    vxorpd  %ymm1, %ymm1, %ymm1
    testq   %rcx, %rcx
    jz      .cnd_done_vec
    movq    %rcx, %rax
    shrq    $2, %rax       /* n/4 */
    jz      .cnd_scalar
.cnd_vec_loop:
    vmovupd (%rdi), %ymm2
    vmovupd %ymm2, (%rsi)
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .cnd_vec_loop
    vaddpd  %ymm1, %ymm0, %ymm0
.cnd_scalar:
    andq    $3, %rcx
    jz      .cnd_hsum
.cnd_sca_loop:
    vmovsd  (%rdi), %xmm2
    vmovsd  %xmm2, (%rsi)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .cnd_sca_loop
.cnd_hsum:
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0
.cnd_done_vec:
    ret

.size copy_and_dot, .-copy_and_dot

/*======================================================================
 * dot_product: return dot(a,b)
 * rdi=a, rsi=b, rcx=n
 *======================================================================*/
.type dot_product, @function
dot_product:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    testq   %rcx, %rcx
    jz      .dp_done_vec
    movq    %rcx, %rax
    shrq    $2, %rax
    jz      .dp_scalar
.dp_vec_loop:
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .dp_vec_loop
    vaddpd  %ymm1, %ymm0, %ymm0
.dp_scalar:
    andq    $3, %rcx
    jz      .dp_hsum
.dp_sca_loop:
    vmovsd  (%rdi), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .dp_sca_loop
.dp_hsum:
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0
.dp_done_vec:
    ret

.size dot_product, .-dot_product

/*======================================================================
 * axpy: dst += alpha * src
 * rdi=src, rsi=dst, rcx=n, xmm0=alpha
 *======================================================================*/
.type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0
    testq   %rcx, %rcx
    jz      .axpy_done
    movq    %rcx, %rax
    shrq    $2, %rax
    jz      .axpy_scalar
.axpy_vec_loop:
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rsi), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .axpy_vec_loop
.axpy_scalar:
    andq    $3, %rcx
    jz      .axpy_done
.axpy_sca_loop:
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .axpy_sca_loop
.axpy_done:
    ret

.size axpy, .-axpy

/*======================================================================
 * axpy2: dst = src1 + beta * src2
 * rdi=src1, rsi=src2, rdx=dst, rcx=n, xmm0=beta
 *======================================================================*/
.type axpy2, @function
axpy2:
    vbroadcastsd %xmm0, %ymm0
    testq   %rcx, %rcx
    jz      .axpy2_done
    movq    %rcx, %rax
    shrq    $2, %rax
    jz      .axpy2_scalar
.axpy2_vec_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .axpy2_vec_loop
.axpy2_scalar:
    andq    $3, %rcx
    jz      .axpy2_done
.axpy2_sca_loop:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .axpy2_sca_loop
.axpy2_done:
    ret

.size axpy2, .-axpy2

/*======================================================================
 * stencil_sub_b: out = b - A(u)  (Corrected Register Allocation)
 *======================================================================*/
.type stencil_sub_b, @function
stencil_sub_b:
    pushq   %r10
    pushq   %r11
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13    /* out */
    movq    %rsi, %r14    /* u */
    movq    %rdx, %r15    /* b */
    /* r8 = stride_i (elements) */
    /* rbx = nx, rbp = ny, r12 = nz */

    movq    %r8, %rax
    salq    $3, %rax
    movq    %rax, %r8     /* stride_i8 */

    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %rcx    /* nz8 */

    vbroadcastsd .const_six(%rip), %ymm7

    xorq    %r10, %r10        /* i */
.loop_i_sb:
    cmpq    %rbx, %r10
    jge     .end_i_sb

    xorq    %r11, %r11        /* j */
.loop_j_sb:
    cmpq    %rbp, %r11
    jge     .end_j_sb

    movq    %r10, %rax
    mulq    %rbp
    addq    %r11, %rax
    mulq    %r12
    movq    %rax, %rsi        /* base_idx */

    leaq    (%r14,%rsi,8), %r9    /* u_base */
    leaq    (%r15,%rsi,8), %rdi   /* b_base */
    leaq    (%r13,%rsi,8), %rsi   /* out_base */

    xorq    %rax, %rax        /* k */
    movq    %r12, %rdx
    subq    $4, %rdx
.loop_k_vec_sb:
    cmpq    %rdx, %rax
    jg      .loop_k_sca_sb

    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    /* left */
    testq   %rax, %rax
    jz      .L_nl_sb
    vmovupd -32(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nl_sb:

    /* right */
    leaq    4(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_sb
    vmovupd 32(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nr_sb:

    /* down (j-1) */
    testq   %r11, %r11
    jz      .L_nd_sb
    vmovupd (%r9,%rcx,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nd_sb:

    /* up (j+1) */
    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_sb
    vmovupd (%r9,%rcx,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nu_sb:

    /* back (i-1) */
    testq   %r10, %r10
    jz      .L_nb_sb
    leaq    (%r9,%rax,8), %rdx
    subq    %r8, %rdx
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nb_sb:

    /* front (i+1) */
    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_sb
    leaq    (%r9,%rax,8), %rdx
    addq    %r8, %rdx
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nf_sb:

    /* out = b - val */
    vmovupd (%rdi,%rax,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)

    addq    $4, %rax
    jmp     .loop_k_vec_sb

.loop_k_sca_sb:
    addq    $4, %rdx
.loop_k_sca_sb1:
    cmpq    %r12, %rax
    jge     .end_k_sb

    vmovsd  (%r9,%rax,8), %xmm0
    mulsd   .const_six(%rip), %xmm0

    testq   %rax, %rax
    jz      .L_nl_s1
    vmovsd  -8(%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nl_s1:

    leaq    1(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_s1
    vmovsd  8(%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nr_s1:

    testq   %r11, %r11
    jz      .L_nd_s1
    vmovsd  (%r9,%rcx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nd_s1:

    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_s1
    vmovsd  (%r9,%rcx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nu_s1:

    testq   %r10, %r10
    jz      .L_nb_s1
    leaq    (%r9,%rax,8), %rdx
    subq    %r8, %rdx
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nb_s1:

    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_s1
    leaq    (%r9,%rax,8), %rdx
    addq    %r8, %rdx
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nf_s1:

    vmovsd  (%rdi,%rax,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    incq    %rax
    jmp     .loop_k_sca_sb1

.end_k_sb:
    incq    %r11
    jmp     .loop_j_sb
.end_j_sb:
    incq    %r10
    jmp     .loop_i_sb
.end_i_sb:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r11
    popq    %r10
    ret

.size stencil_sub_b, .-stencil_sub_b
