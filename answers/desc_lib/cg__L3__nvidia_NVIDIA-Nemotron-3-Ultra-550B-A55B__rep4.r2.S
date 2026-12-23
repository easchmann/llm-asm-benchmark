.section .rodata
.align 32
zero32: .double 0.0, 0.0, 0.0, 0.0
.align 8
const_6: .double 6.0

.section .text
.globl cg
.type cg, @function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    sub $256, %rsp            /* enlarged stack frame for temporaries */

    mov %rdi, -8(%rbp)        /* nx */
    mov %rsi, -16(%rbp)       /* ny */
    mov %rdx, -24(%rbp)       /* nz */
    mov %rcx, -32(%rbp)       /* iters */
    mov %r8,  -40(%rbp)       /* b_ptr */
    mov %r9,  -48(%rbp)       /* x_ptr */
    mov 56(%rbp), %rax        /* work_ptr */
    mov %rax, -56(%rbp)

    /* N = nx*ny*nz */
    mov -8(%rbp), %rax
    mov -16(%rbp), %rcx
    mul %rcx
    mov -24(%rbp), %rcx
    mul %rcx
    mov %rax, -64(%rbp)       /* N */

    /* stride_i = ny*nz */
    mov -16(%rbp), %rax
    mov -24(%rbp), %rcx
    mul %rcx
    mov %rax, -72(%rbp)

    /* stride_j = nz */
    mov -24(%rbp), %rax
    mov %rax, -80(%rbp)

    /* byte strides */
    mov -72(%rbp), %rax
    shl $3, %rax
    mov %rax, -88(%rbp)       /* stride_i_bytes */
    mov -80(%rbp), %rax
    shl $3, %rax
    mov %rax, -96(%rbp)       /* stride_j_bytes */

    /* work pointers */
    mov -56(%rbp), %rax       /* work */
    mov %rax, -104(%rbp)      /* r */
    mov -64(%rbp), %rcx       /* N */
    lea (%rax,%rcx,8), %rdx
    mov %rdx, -112(%rbp)      /* p */
    mov %rcx, %rdx
    shl $1, %rdx              /* 2*N */
    lea (%rax,%rdx,8), %rdx
    mov %rdx, -120(%rbp)      /* Ap */

    vmovupd zero32(%rip), %ymm15
    movsd const_6(%rip), %xmm14

    /* ============================================================
     * Stencil 1: A*x -> Ap
     * ============================================================ */
    mov -48(%rbp), %r14       /* x */
    mov -120(%rbp), %r15      /* Ap */
    mov -24(%rbp), %r13       /* nz */
    xor %r12, %r12            /* i */
.L_s1_i:
    xor %r11, %r11            /* j */
.L_s1_j:
    mov -88(%rbp), %r8
    mov -96(%rbp), %r9
    mov %r12, %rax
    imul %r8, %rax
    mov %r11, %rcx
    imul %r9, %rcx
    add %rcx, %rax
    lea (%r14,%rax), %rsi     /* src line base */
    lea (%r15,%rax), %rdi     /* dest line base */

    mov %rsi, -136(%rbp)      /* center */
    mov %rsi, %rax
    sub %r8, %rax
    mov %rax, -144(%rbp)      /* im1 */
    mov %rsi, %rax
    add %r8, %rax
    mov %rax, -152(%rbp)      /* ip1 */
    mov %rsi, %rax
    sub %r9, %rax
    mov %rax, -160(%rbp)      /* jm1 */
    mov %rsi, %rax
    add %r9, %rax
    mov %rax, -168(%rbp)      /* jp1 */

    mov -8(%rbp), %r8         /* nx */
    mov -16(%rbp), %r9        /* ny */
    xor %r10, %r10            /* k */
.L_s1_k:
    movsd (%rsi,%r10,8), %xmm0
    mulsd %xmm14, %xmm0

    test %r10, %r10
    jz .L_s1_kl
    movsd -8(%rsi,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s1_kl:

    mov %r13, %rax
    dec %rax
    cmp %r10, %rax
    jz .L_s1_kr
    movsd 8(%rsi,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s1_kr:

    test %r12, %r12
    jz .L_s1_im1
    mov -144(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s1_im1:

    mov %r8, %rax
    dec %rax
    cmp %r12, %rax
    jz .L_s1_ip1
    mov -152(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s1_ip1:

    test %r11, %r11
    jz .L_s1_jm1
    mov -160(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s1_jm1:

    mov %r9, %rax
    dec %rax
    cmp %r11, %rax
    jz .L_s1_jp1
    mov -168(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s1_jp1:

    movsd %xmm0, (%rdi,%r10,8)

    inc %r10
    cmp %r10, %r13
    jl .L_s1_k

    inc %r11
    cmp %r11, %r9
    jl .L_s1_j

    inc %r12
    cmp %r12, %r8
    jl .L_s1_i

    /* ============================================================
     * r = b - Ap
     * ============================================================ */
    mov -64(%rbp), %rcx
    mov -104(%rbp), %rsi
    mov -40(%rbp), %rdi
    mov -120(%rbp), %rdx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_sub_scalar
.L_sub_vec:
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_sub_vec
    cmp %rax, %rcx
    je .L_sub_done
.L_sub_scalar:
    movsd (%rdi,%rax,8), %xmm0
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    cmp %rax, %rcx
    jl .L_sub_scalar
.L_sub_done:

    /* ============================================================
     * p = r
     * ============================================================ */
    mov -104(%rbp), %rsi
    mov -112(%rbp), %rdi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_copy_scalar
.L_copy_vec:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_copy_vec
    cmp %rax, %rcx
    je .L_copy_done
.L_copy_scalar:
    movsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    cmp %rax, %rcx
    jl .L_copy_scalar
.L_copy_done:

    /* ============================================================
     * rsold = dot(r,r)
     * ============================================================ */
    mov -104(%rbp), %rsi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    cmp $4, %rcx
    jl .L_dot_scalar
.L_dot_vec:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    cmp %rcx, %rax
    jl .L_dot_vec
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmp %rax, %rcx
    je .L_dot_done
.L_dot_scalar:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rax, %rcx
    jl .L_dot_scalar
.L_dot_done:
    /* rsold in xmm0 */

    /* Check iters */
    mov -32(%rbp), %rcx
    test %rcx, %rcx
    jz .L_cg_done

    /* ============================================================
     * Main CG loop
     * ============================================================ */
    mov -104(%rbp), %r8       /* r */
    mov -112(%rbp), %r9       /* p */
    mov -120(%rbp), %r10      /* Ap */
    mov -40(%rbp), %r11       /* b */
    mov -48(%rbp), %r12       /* x */
    mov -64(%rbp), %r13       /* N */
    xor %rax, %rax            /* iter */
.L_cg_iter:
    /* Ap = A*p */
    mov %r9, %r14             /* src = p */
    mov %r10, %r15            /* dest = Ap */
    mov -24(%rbp), %r13       /* nz */
    xor %r12, %r12            /* i */
.L_s2_i:
    xor %r11, %r11            /* j */
.L_s2_j:
    mov -88(%rbp), %r8
    mov -96(%rbp), %r9
    mov %r12, %rax
    imul %r8, %rax
    mov %r11, %rcx
    imul %r9, %rcx
    add %rcx, %rax
    lea (%r14,%rax), %rsi
    lea (%r15,%rax), %rdi

    mov %rsi, -136(%rbp)
    mov %rsi, %rax
    sub %r8, %rax
    mov %rax, -144(%rbp)
    mov %rsi, %rax
    add %r8, %rax
    mov %rax, -152(%rbp)
    mov %rsi, %rax
    sub %r9, %rax
    mov %rax, -160(%rbp)
    mov %rsi, %rax
    add %r9, %rax
    mov %rax, -168(%rbp)

    mov -8(%rbp), %r8
    mov -16(%rbp), %r9
    xor %r10, %r10
.L_s2_k:
    movsd (%rsi,%r10,8), %xmm0
    mulsd %xmm14, %xmm0

    test %r10, %r10
    jz .L_s2_kl
    movsd -8(%rsi,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s2_kl:

    mov %r13, %rax
    dec %rax
    cmp %r10, %rax
    jz .L_s2_kr
    movsd 8(%rsi,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s2_kr:

    test %r12, %r12
    jz .L_s2_im1
    mov -144(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s2_im1:

    mov %r8, %rax
    dec %rax
    cmp %r12, %rax
    jz .L_s2_ip1
    mov -152(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s2_ip1:

    test %r11, %r11
    jz .L_s2_jm1
    mov -160(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s2_jm1:

    mov %r9, %rax
    dec %rax
    cmp %r11, %rax
    jz .L_s2_jp1
    mov -168(%rbp), %rax
    movsd (%rax,%r10,8), %xmm1
    subsd %xmm1, %xmm0
.L_s2_jp1:

    movsd %xmm0, (%rdi,%r10,8)

    inc %r10
    cmp %r10, %r13
    jl .L_s2_k

    inc %r11
    cmp %r11, %r9
    jl .L_s2_j

    inc %r12
    cmp %r12, %r8
    jl .L_s2_i

    /* pAp = dot(p, Ap) */
    mov %r9, %rsi
    mov %r10, %rdi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    vxorpd %ymm1, %ymm1, %ymm1
    cmp $4, %rcx
    jl .L_pAp_scalar
.L_pAp_vec:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdi,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %rax
    cmp %rcx, %rax
    jl .L_pAp_vec
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    cmp %rax, %rcx
    je .L_pAp_done
.L_pAp_scalar:
    movsd (%rsi,%rax,8), %xmm2
    movsd (%rdi,%rax,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rax
    cmp %rax, %rcx
    jl .L_pAp_scalar
.L_pAp_done:
    /* pAp in xmm1 */

    /* alpha = rsold / pAp */
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2        /* xmm2 = alpha */

    /* x = x + alpha * p */
    vbroadcastsd %xmm2, %ymm2
    mov %r12, %rdi
    mov %r9, %rsi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_axpy_x_scalar
.L_axpy_x_vec:
    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rax,8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_axpy_x_vec
    cmp %rax, %rcx
    je .L_axpy_x_done
.L_axpy_x_scalar:
    movsd (%rsi,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rdi,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdi,%rax,8)
    inc %rax
    cmp %rax, %rcx
    jl .L_axpy_x_scalar
.L_axpy_x_done:

    /* r = r - alpha * Ap */
    vbroadcastsd %xmm2, %ymm2
    mov %r8, %rdi
    mov %r10, %rsi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_axpy_r_scalar
.L_axpy_r_vec:
    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi,%rax,8), %ymm4
    vsubpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rax,8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_axpy_r_vec
    cmp %rax, %rcx
    je .L_axpy_r_done
.L_axpy_r_scalar:
    movsd (%rsi,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rdi,%rax,8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%rdi,%rax,8)
    inc %rax
    cmp %rax, %rcx
    jl .L_axpy_r_scalar
.L_axpy_r_done:

    /* rsnew = dot(r,r) */
    mov %r8, %rsi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    vxorpd %ymm1, %ymm1, %ymm1
    cmp $4, %rcx
    jl .L_rsnew_scalar
.L_rsnew_vec:
    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add $4, %rax
    cmp %rcx, %rax
    jl .L_rsnew_vec
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    cmp %rax, %rcx
    je .L_rsnew_done
.L_rsnew_scalar:
    movsd (%rsi,%rax,8), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    inc %rax
    cmp %rax, %rcx
    jl .L_rsnew_scalar
.L_rsnew_done:
    /* rsnew in xmm1, rsold in xmm0 */

    /* beta = rsnew / rsold */
    movapd %xmm1, %xmm3
    divsd %xmm0, %xmm3        /* xmm3 = beta */
    movapd %xmm1, %xmm0       /* rsold = rsnew */

    /* p = r + beta * p */
    vbroadcastsd %xmm3, %ymm3
    mov %r8, %rsi
    mov %r9, %rdi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_pupd_scalar
.L_pupd_vec:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd (%rdi,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax,8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_pupd_vec
    cmp %rax, %rcx
    je .L_pupd_done
.L_pupd_scalar:
    movsd (%rsi,%rax,8), %xmm4
    movsd (%rdi,%rax,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdi,%rax,8)
    inc %rax
    cmp %rax, %rcx
    jl .L_pupd_scalar
.L_pupd_done:

    inc %rax
    cmp -32(%rbp), %rax
    jl .L_cg_iter

.L_cg_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size cg, .-cg
