.section .rodata
.align 32
.const_six:    .double 6.0
.const_mone:   .double -1.0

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

    subq    $56, %rsp         /* 16-byte align: 6*8=48 pushed, +56=104=8mod16? Wait. RSP at entry 8mod16. Push 6 regs -> 0mod16. Sub 56 -> 8mod16. Call requires 0mod16. */
    /* Fix: subq $48, %rsp -> 48+48=96=0mod16. Or subq $8 more. Let's use subq $48. Slots: 0,8,16,24,32,40. 6 slots. */
    subq    $48, %rsp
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

    /* r = b - A(x) */
    movq    24(%rsp), %rdi    /* out = r */
    movq    %r15, %rsi        /* u = x */
    movq    %r14, %rdx        /* b */
    movq    16(%rsp), %r8     /* stride_i */
    call    stencil_sub_b

    /* rr = r.r; p = r */
    movq    24(%rsp), %rdi    /* src = r */
    movq    32(%rsp), %rsi    /* dst = p */
    movq    8(%rsp), %rcx     /* n = N */
    call    copy_and_dot
    movsd   %xmm0, %xmm1      /* xmm1 = rr */

    testq   %r13, %r13
    jz      cg_done

cg_loop:
    /* q = A(p) */
    movq    40(%rsp), %rdi    /* out = q */
    movq    32(%rsp), %rsi    /* u = p */
    movq    16(%rsp), %r8     /* stride_i */
    call    stencil

    /* alpha = rr / (p.q) */
    movq    32(%rsp), %rdi    /* a = p */
    movq    40(%rsp), %rsi    /* b = q */
    movq    8(%rsp), %rcx     /* n = N */
    call    dot_product
    divsd   %xmm0, %xmm1      /* xmm1 = alpha */

    /* x += alpha * p */
    movq    32(%rsp), %rdi    /* src = p */
    movq    %r15, %rsi        /* dst = x */
    movq    8(%rsp), %rcx     /* n = N */
    call    axpy              /* xmm0 = alpha (already there) */

    /* r -= alpha * q  -> r += (-alpha) * q */
    movq    40(%rsp), %rdi    /* src = q */
    movq    24(%rsp), %rsi    /* dst = r */
    movq    8(%rsp), %rcx     /* n = N */
    movsd   %xmm1, %xmm0
    mulsd   .const_mone(%rip), %xmm0  /* xmm0 = -alpha */
    call    axpy

    /* rr_new = r.r */
    movq    24(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    8(%rsp), %rcx
    call    dot_product
    movsd   %xmm0, %xmm2      /* xmm2 = rr_new */

    /* beta = rr_new / rr */
    movsd   %xmm1, %xmm0      /* xmm0 = rr */
    divsd   %xmm0, %xmm2      /* xmm2 = beta */

    /* p = r + beta * p */
    movq    24(%rsp), %rdi    /* src1 = r */
    movq    32(%rsp), %rsi    /* src2 = p */
    movq    32(%rsp), %rdx    /* dst = p */
    movq    8(%rsp), %rcx     /* n = N */
    movsd   %xmm2, %xmm0      /* xmm0 = beta */
    call    axpy2

    movsd   %xmm2, %xmm1      /* rr = rr_new */
    decq    %r13
    jnz     cg_loop

cg_done:
    movsd   %xmm1, %xmm0      /* return rr */
    addq    $48, %rsp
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

    movq    %rdi, %r13    /* save out */
    movq    %rsi, %r14    /* save u */
    movq    %rdx, %r15    /* save b */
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
    leaq    (%r13,%rsi,8), %rsi   /* out_base */

    /* Neighbor bases */
    movq    %r9, %r10           /* u_down */
    subq    %rcx, %r10
    movq    %r9, %r11           /* u_up */
    addq    %rcx, %r11
    movq    %r9, %r13           /* u_back */
    subq    %r8, %r13
    movq    %r9, %r14           /* u_front */
    addq    %r8, %r14

    xorq    %rax, %rax        /* k = 0 */
    movq    %r12, %rdx
    subq    $4, %rdx
.loop_k_vec_sb:
    cmpq    %rdx, %rax
    jg      .loop_k_sca_sb

    vmovupd (%r9,%rax,8), %ymm0     /* center */
    vmulpd  %ymm7, %ymm0, %ymm0     /* 6*u */

    /* left (k-1) */
    testq   %rax, %rax
    jz      .L_nl_sb
    vmovupd -8(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nl_sb:

    /* right (k+1) */
    leaq    4(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_sb
    vmovupd 8(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nr_sb:

    /* down (j-1) */
    testq   %r11, %r11        /* j == 0? r11 is j counter */
    jz      .L_nd_sb
    vmovupd (%r10,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nd_sb:

    /* up (j+1) */
    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_sb
    vmovupd (%r11,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nu_sb:

    /* back (i-1) */
    testq   %r10, %r10        /* i == 0? r10 is i counter */
    jz      .L_nb_sb
    vmovupd (%r13,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nb_sb:

    /* front (i+1) */
    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_sb
    vmovupd (%r14,%rax,8), %ymm1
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
    vmovsd  (%r10,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nd_s1:

    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_s1
    vmovsd  (%r11,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nu_s1:

    testq   %r10, %r10
    jz      .L_nb_s1
    vmovsd  (%r13,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nb_s1:

    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_s1
    vmovsd  (%r14,%rax,8), %xmm1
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

    movq    %rdi, %r13    /* save out */
    movq    %rsi, %r14    /* save u */
    /* r8 = stride_i */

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

    /* Neighbor bases */
    movq    %r9, %r10           /* u_down */
    subq    %rcx, %r10
    movq    %r9, %r11           /* u_up */
    addq    %rcx, %r11
    movq    %r9, %r13           /* u_back */
    subq    %r8, %r13
    movq    %r9, %r14           /* u_front */
    addq    %r8, %r14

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
    vmovupd -8(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nl_st:

    leaq    4(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_st
    vmovupd 8(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nr_st:

    testq   %r11, %r11
    jz      .L_nd_st
    vmovupd (%r10,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nd_st:

    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_st
    vmovupd (%r11,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nu_st:

    testq   %r10, %r10
    jz      .L_nb_st
    vmovupd (%r13,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.L_nb_st:

    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_st
    vmovupd (%r14,%rax,8), %ymm1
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

    vmovsd  (%r9,%rax,8), %xmm0
    mulsd   .const_six(%rip), %xmm0

    testq   %rax, %rax
    jz      .L_nl_s1_st
    vmovsd  -8(%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nl_s1_st:

    leaq    1(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L_nr_s1_st
    vmovsd  8(%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nr_s1_st:

    testq   %r11, %r11
    jz      .L_nd_s1_st
    vmovsd  (%r10,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nd_s1_st:

    movq    %rbp, %rdx
    decq    %rdx
    cmpq    %r11, %rdx
    jl      .L_nu_s1_st
    vmovsd  (%r11,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nu_s1_st:

    testq   %r10, %r10
    jz      .L_nb_s1_st
    vmovsd  (%r13,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nb_s1_st:

    movq    %rbx, %rdx
    decq    %rdx
    cmpq    %r10, %rdx
    jl      .L_nf_s1_st
    vmovsd  (%r14,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.L_nf_s1_st:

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

