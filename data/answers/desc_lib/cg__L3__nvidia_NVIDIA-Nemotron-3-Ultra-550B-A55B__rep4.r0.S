.section .rodata
.align 32
zero32: .double 0.0, 0.0, 0.0, 0.0
.align 8
const_6: .double 6.0

.section .text
.globl cg
.type cg, @function
cg:
    /* Prologue: save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    sub $128, %rsp            /* local stack frame */

    /* Store arguments */
    mov %rdi, -8(%rbp)        /* nx */
    mov %rsi, -16(%rbp)       /* ny */
    mov %rdx, -24(%rbp)       /* nz */
    mov %rcx, -32(%rbp)       /* iters */
    mov %r8,  -40(%rbp)       /* b_ptr */
    mov %r9,  -48(%rbp)       /* x_ptr */
    mov 56(%rbp), %rax        /* work_ptr (7th argument) */
    mov %rax, -56(%rbp)

    /* Compute N = nx * ny * nz */
    mov -8(%rbp), %rax
    mov -16(%rbp), %rcx
    mul %rcx
    mov -24(%rbp), %rcx
    mul %rcx
    mov %rax, -64(%rbp)       /* N */

    /* stride_i = ny * nz */
    mov -16(%rbp), %rax
    mov -24(%rbp), %rcx
    mul %rcx
    mov %rax, -72(%rbp)       /* stride_i (elements) */

    /* stride_j = nz */
    mov -24(%rbp), %rax
    mov %rax, -80(%rbp)       /* stride_j */

    /* Byte strides */
    mov -72(%rbp), %rax
    shl $3, %rax
    mov %rax, -88(%rbp)       /* stride_i_bytes */
    mov -80(%rbp), %rax
    shl $3, %rax
    mov %rax, -96(%rbp)       /* stride_j_bytes */

    /* Vector pointers */
    mov -56(%rbp), %rax       /* work_ptr */
    mov %rax, -104(%rbp)      /* r_ptr */
    mov -64(%rbp), %rcx       /* N */
    lea (%rax,%rcx,8), %rdx
    mov %rdx, -112(%rbp)      /* p_ptr */
    lea (%rax,%rcx,16), %rdx
    mov %rdx, -120(%rbp)      /* Ap_ptr */

    /* Load zero vector and constant 6.0 */
    vmovupd zero32(%rip), %ymm15
    movsd const_6(%rip), %xmm14

    /* ============================================================
     * First stencil: A*x -> Ap
     * ============================================================ */
    mov -48(%rbp), %r14       /* src = x_ptr */
    mov -120(%rbp), %r15      /* dest = Ap_ptr */
    mov -88(%rbp), %r8        /* stride_i_bytes */
    mov -96(%rbp), %r9        /* stride_j_bytes */
    mov -24(%rbp), %r13       /* nz */

    /* Stencil code (uses r14=src, r15=dest, r8,r9=strides, r13=nz) */
    xor %rbx, %rbx            /* i = 0 */
.L_stencil1_i_loop:
    xor %rbp, %rbp            /* j = 0 */
.L_stencil1_j_loop:
    mov -88(%rbp), %r8
    mov -96(%rbp), %r9
    mov %rbx, %rax
    imul %r8, %rax
    mov %rbp, %rcx
    imul %r9, %rcx
    add %rcx, %rax
    lea (%r14, %rax), %rsi    /* src_line_base */
    lea (%r15, %rax), %rdi    /* dest_line_base */

    mov %rsi, %r10
    sub %r8, %r10             /* im1_base */
    mov %rsi, %r11
    add %r8, %r11             /* ip1_base */
    mov %rsi, %rax
    sub %r9, %rax             /* jm1_base */
    mov %rsi, %rcx
    add %r9, %rcx             /* jp1_base */

    mov -8(%rbp), %r8         /* nx */
    mov -16(%rbp), %r9        /* ny */

    xor %r12, %r12            /* k = 0 */
.L_stencil1_k_loop:
    movsd (%rsi, %r12, 8), %xmm0
    mulsd %xmm14, %xmm0

    test %r12, %r12
    jz .L_stencil1_skip_left
    movsd -8(%rsi, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil1_skip_left:

    mov %r13, %rdx
    dec %rdx
    cmp %r12, %rdx
    jz .L_stencil1_skip_right
    movsd 8(%rsi, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil1_skip_right:

    test %rbx, %rbx
    jz .L_stencil1_skip_im1
    movsd (%r10, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil1_skip_im1:

    mov %r8, %rdx
    dec %rdx
    cmp %rbx, %rdx
    jz .L_stencil1_skip_ip1
    movsd (%r11, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil1_skip_ip1:

    test %rbp, %rbp
    jz .L_stencil1_skip_jm1
    movsd (%rax, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil1_skip_jm1:

    mov %r9, %rdx
    dec %rdx
    cmp %rbp, %rdx
    jz .L_stencil1_skip_jp1
    movsd (%rcx, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil1_skip_jp1:

    movsd %xmm0, (%rdi, %r12, 8)

    inc %r12
    cmp %r12, %r13
    jl .L_stencil1_k_loop

    inc %rbp
    mov -16(%rbp), %rdx
    cmp %rbp, %rdx
    jl .L_stencil1_j_loop

    inc %rbx
    mov -8(%rbp), %rdx
    cmp %rbx, %rdx
    jl .L_stencil1_i_loop

    /* ============================================================
     * r = b - Ap
     * ============================================================ */
    mov -64(%rbp), %rcx       /* N */
    mov -104(%rbp), %rsi      /* r_ptr */
    mov -40(%rbp), %rdi       /* b_ptr */
    mov -120(%rbp), %rdx      /* Ap_ptr */
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_sub_scalar
.L_sub_vec:
    vmovupd (%rdi, %rax, 8), %ymm0
    vmovupd (%rdx, %rax, 8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %rax, 8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_sub_vec
    cmp %rax, %rcx
    je .L_sub_done
.L_sub_scalar:
    movsd (%rdi, %rax, 8), %xmm0
    movsd (%rdx, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jl .L_sub_scalar
.L_sub_done:

    /* ============================================================
     * p = r
     * ============================================================ */
    mov -104(%rbp), %rsi      /* r_ptr */
    mov -112(%rbp), %rdi      /* p_ptr */
    mov -64(%rbp), %rcx       /* N */
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_copy_scalar
.L_copy_vec:
    vmovupd (%rsi, %rax, 8), %ymm0
    vmovupd %ymm0, (%rdi, %rax, 8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_copy_vec
    cmp %rax, %rcx
    je .L_copy_done
.L_copy_scalar:
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%rdi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jl .L_copy_scalar
.L_copy_done:

    /* ============================================================
     * rsold = dot(r, r)
     * ============================================================ */
    mov -104(%rbp), %rsi      /* r_ptr */
    mov -64(%rbp), %rcx       /* N */
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    cmp $4, %rcx
    jl .L_dot_scalar
.L_dot_vec:
    vmovupd (%rsi, %rax, 8), %ymm1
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
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rax, %rcx
    jl .L_dot_scalar
.L_dot_done:
    /* rsold in xmm0 */

    /* Check if iters == 0 */
    mov -32(%rbp), %rcx
    test %rcx, %rcx
    jz .L_cg_done

    /* ============================================================
     * Main CG iteration loop
     * ============================================================ */
    /* Load frequently used pointers into registers */
    mov -104(%rbp), %r8       /* r_ptr */
    mov -112(%rbp), %r9       /* p_ptr */
    mov -120(%rbp), %r10      /* Ap_ptr */
    mov -40(%rbp), %r11       /* b_ptr */
    mov -48(%rbp), %r12       /* x_ptr */
    mov -64(%rbp), %r13       /* N */

    xor %rax, %rax            /* iter counter */
.L_cg_iter_loop:
    /* ---------- Ap = A*p ---------- */
    mov %r9, %rbx             /* save p_ptr */
    mov %r10, %r15            /* dest = Ap_ptr */
    mov %rbx, %r14            /* src = p_ptr */
    mov -88(%rbp), %r8        /* stride_i_bytes */
    mov -96(%rbp), %r9        /* stride_j_bytes */
    mov -24(%rbp), %r13       /* nz */

    /* Second stencil (same as first but with different labels) */
    xor %rbx, %rbx            /* i = 0 */
.L_stencil2_i_loop:
    xor %rbp, %rbp            /* j = 0 */
.L_stencil2_j_loop:
    mov -88(%rbp), %r8
    mov -96(%rbp), %r9
    mov %rbx, %rax
    imul %r8, %rax
    mov %rbp, %rcx
    imul %r9, %rcx
    add %rcx, %rax
    lea (%r14, %rax), %rsi
    lea (%r15, %rax), %rdi

    mov %rsi, %r10
    sub %r8, %r10
    mov %rsi, %r11
    add %r8, %r11
    mov %rsi, %rax
    sub %r9, %rax
    mov %rsi, %rcx
    add %r9, %rcx

    mov -8(%rbp), %r8
    mov -16(%rbp), %r9

    xor %r12, %r12
.L_stencil2_k_loop:
    movsd (%rsi, %r12, 8), %xmm0
    mulsd %xmm14, %xmm0

    test %r12, %r12
    jz .L_stencil2_skip_left
    movsd -8(%rsi, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil2_skip_left:

    mov %r13, %rdx
    dec %rdx
    cmp %r12, %rdx
    jz .L_stencil2_skip_right
    movsd 8(%rsi, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil2_skip_right:

    test %rbx, %rbx
    jz .L_stencil2_skip_im1
    movsd (%r10, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil2_skip_im1:

    mov %r8, %rdx
    dec %rdx
    cmp %rbx, %rdx
    jz .L_stencil2_skip_ip1
    movsd (%r11, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil2_skip_ip1:

    test %rbp, %rbp
    jz .L_stencil2_skip_jm1
    movsd (%rax, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil2_skip_jm1:

    mov %r9, %rdx
    dec %rdx
    cmp %rbp, %rdx
    jz .L_stencil2_skip_jp1
    movsd (%rcx, %r12, 8), %xmm1
    subsd %xmm1, %xmm0
.L_stencil2_skip_jp1:

    movsd %xmm0, (%rdi, %r12, 8)

    inc %r12
    cmp %r12, %r13
    jl .L_stencil2_k_loop

    inc %rbp
    mov -16(%rbp), %rdx
    cmp %rbp, %rdx
    jl .L_stencil2_j_loop

    inc %rbx
    mov -8(%rbp), %rdx
    cmp %rbx, %rdx
    jl .L_stencil2_i_loop

    mov %rbx, %r9             /* restore p_ptr */

    /* ---------- pAp = dot(p, Ap) ---------- */
    mov %r9, %rsi
    mov %r10, %rdi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    vxorpd %ymm1, %ymm1, %ymm1
    cmp $4, %rcx
    jl .L_pAp_scalar
.L_pAp_vec:
    vmovupd (%rsi, %rax, 8), %ymm2
    vmovupd (%rdi, %rax, 8), %ymm3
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
    movsd (%rsi, %rax, 8), %xmm2
    movsd (%rdi, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rax
    cmp %rax, %rcx
    jl .L_pAp_scalar
.L_pAp_done:
    /* pAp in xmm1 */

    /* ---------- alpha = rsold / pAp ---------- */
    movapd %xmm0, %xmm2       /* alpha = rsold */
    divsd %xmm1, %xmm2        /* alpha = rsold / pAp */

    /* ---------- x = x + alpha * p ---------- */
    vbroadcastsd %xmm2, %ymm2
    mov %r12, %rdi            /* x_ptr */
    mov %r9, %rsi             /* p_ptr */
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_axpy_x_scalar
.L_axpy_x_vec:
    vmovupd (%rsi, %rax, 8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi, %rax, 8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi, %rax, 8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_axpy_x_vec
    cmp %rax, %rcx
    je .L_axpy_x_done
.L_axpy_x_scalar:
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rdi, %rax, 8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jl .L_axpy_x_scalar
.L_axpy_x_done:

    /* ---------- r = r - alpha * Ap ---------- */
    vbroadcastsd %xmm2, %ymm2
    mov %r8, %rdi             /* r_ptr */
    mov %r10, %rsi            /* Ap_ptr */
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_axpy_r_scalar
.L_axpy_r_vec:
    vmovupd (%rsi, %rax, 8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi, %rax, 8), %ymm4
    vsubpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi, %rax, 8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_axpy_r_vec
    cmp %rax, %rcx
    je .L_axpy_r_done
.L_axpy_r_scalar:
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rdi, %rax, 8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%rdi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jl .L_axpy_r_scalar
.L_axpy_r_done:

    /* ---------- rsnew = dot(r, r) ---------- */
    mov %r8, %rsi
    mov -64(%rbp), %rcx
    xor %rax, %rax
    vxorpd %ymm1, %ymm1, %ymm1
    cmp $4, %rcx
    jl .L_rsnew_scalar
.L_rsnew_vec:
    vmovupd (%rsi, %rax, 8), %ymm3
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
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    inc %rax
    cmp %rax, %rcx
    jl .L_rsnew_scalar
.L_rsnew_done:
    /* rsnew in xmm1, rsold in xmm0 */

    /* ---------- beta = rsnew / rsold ---------- */
    movapd %xmm1, %xmm3       /* copy rsnew */
    divsd %xmm0, %xmm3        /* xmm3 = beta */
    movapd %xmm1, %xmm0       /* rsold = rsnew */

    /* ---------- p = r + beta * p ---------- */
    vbroadcastsd %xmm3, %ymm3
    mov %r8, %rsi             /* r_ptr */
    mov %r9, %rdi             /* p_ptr */
    mov -64(%rbp), %rcx
    xor %rax, %rax
    cmp $4, %rcx
    jl .L_p_update_scalar
.L_p_update_vec:
    vmovupd (%rsi, %rax, 8), %ymm4
    vmovupd (%rdi, %rax, 8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rax, 8)
    add $4, %rax
    cmp %rcx, %rax
    jl .L_p_update_vec
    cmp %rax, %rcx
    je .L_p_update_done
.L_p_update_scalar:
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%rdi, %rax, 8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jl .L_p_update_scalar
.L_p_update_done:

    /* Next iteration */
    inc %rax
    cmp -32(%rbp), %rax
    jl .L_cg_iter_loop

    /* Return rsold (in xmm0) */
.L_cg_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
