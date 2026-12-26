/*
 * Conjugate Gradient for 3D 7-point Laplacian
 * x86-64 assembly, AT&T syntax, System V ABI
 * Uses AVX2 for vectorized inner loop.
 */

.section .text
.global cg
.type cg, @function
.align 32
cg:
    /* ===== Prologue: save callee-saved registers ===== */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp            /* 128 bytes for local scalars and spill */

    /* ===== Save arguments ===== */
    movq    %rdi, %rbx            /* rbx = nx */
    movq    %rsi, %rbp            /* rbp = ny */
    movq    %rdx, %r12            /* r12 = nz */
    movq    %rcx, %r13            /* r13 = iters */
    movq    %r8,  8(%rsp)         /* b pointer */
    movq    %r9,  16(%rsp)        /* x pointer */
    movq    136(%rsp), %r14       /* work pointer (after 6 pushes + 128 sub = 136) */

    /* ===== Compute constants ===== */
    /* N = nx * ny * nz */
    movq    %rbx, %rax
    imulq   %rbp, %rax
    imulq   %r12, %rax
    movq    %rax, 24(%rsp)        /* N */
    movq    %rax, %r15            /* r15 = N */

    /* stride_i = ny * nz, stride_j = nz */
    movq    %rbp, %rax
    imulq   %r12, %rax
    movq    %rax, 32(%rsp)        /* stride_i */
    movq    %r12, 40(%rsp)        /* stride_j (nz) */

    /* Array pointers in work space */
    movq    %r14, %r14            /* r = work */
    leaq    (%r14,%r15), %r11     /* p = work + N */
    leaq    (%r14,%r15,2), %r10   /* Ap = work + 2*N */

    /* ===== Initial residual: r = b - A*x ===== */
    /* Loop over i, j, k */
    xorq    %rdi, %rdi            /* i = 0 */
loop_i_init:
    cmpq    %rbx, %rdi
    jge     init_done

    xorq    %rsi, %rsi            /* j = 0 */
loop_j_init:
    cmpq    %rbp, %rsi
    jge     next_i_init

    xorq    %rdx, %rdx            /* k = 0 */
loop_k_init:
    cmpq    %r12, %rdx
    jge     next_j_init

    /* Compute linear index: idx = (i*ny + j)*nz + k */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %rcx            /* rcx = idx */

    /* Load x[idx] */
    movq    16(%rsp), %rax        /* x base */
    vmovsd  (%rax,%rcx,8), %xmm0  /* x_center */

    /* Initialize A*x = 6 * x_center */
    vmulsd  .LC6(%rip), %xmm0, %xmm1   /* 6.0 * x_center */

    /* i-1 neighbor */
    testq   %rdi, %rdi
    jz      skip_im1_init
    movq    %rdi, %rax
    decq    %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%rax,%r9,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_im1_init:

    /* i+1 neighbor */
    movq    %rdi, %rax
    incq    %rax
    cmpq    %rbx, %rax
    jge     skip_ip1_init
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%rax,%r9,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_ip1_init:

    /* j-1 neighbor */
    testq   %rsi, %rsi
    jz      skip_jm1_init
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    -1(%rsi), %r8
    addq    %r8, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%rax,%r9,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_jm1_init:

    /* j+1 neighbor */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    1(%rsi), %r8
    addq    %r8, %rax
    cmpq    %rbp, %r8
    jge     skip_jp1_init
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%rax,%r9,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_jp1_init:

    /* k-1 neighbor */
    testq   %rdx, %rdx
    jz      skip_km1_init
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    leaq    -1(%rdx), %r8
    addq    %r8, %rax
    vmovsd  (%rax,%r9,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_km1_init:

    /* k+1 neighbor */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    leaq    1(%rdx), %r8
    addq    %r8, %rax
    cmpq    %r12, %r8
    jge     skip_kp1_init
    vmovsd  (%rax,%r9,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_kp1_init:

    /* r[idx] = b[idx] - A*x[idx] */
    vmovsd  8(%rsp), %rax         /* b base */
    vmovsd  (%rax,%rcx,8), %xmm2  /* b[idx] */
    vsubsd  %xmm1, %xmm2, %xmm2   /* b - A*x */
    vmovsd  %xmm2, (%r14,%rcx,8)  /* r[idx] */

    incq    %rdx                  /* k++ */
    jmp     loop_k_init

next_j_init:
    incq    %rsi                  /* j++ */
    jmp     loop_j_init

next_i_init:
    incq    %rdi                  /* i++ */
    jmp     loop_i_init

init_done:

    /* ===== p = r (copy r to p) ===== */
    movq    24(%rsp), %rcx        /* N */
    xorq    %rax, %rax
copy_r_to_p:
    cmpq    %rcx, %rax
    jge     copy_done
    vmovsd  (%r14,%rax,8), %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     copy_r_to_p
copy_done:

    /* ===== rr = r.r (dot product) ===== */
    call    dot_product           /* returns in xmm0, uses r14=r, rcx=N */
    vmovsd  %xmm0, 48(%rsp)       /* rr_old */

    /* ===== Main CG loop ===== */
    movq    %r13, %rcx            /* iters */
    testq   %rcx, %rcx
    jz      cg_end                /* if iters==0, return rr_old */

    movq    $0, %r13              /* iter counter */

cg_loop:
    /* ----- Compute Ap = A*p ----- */
    /* Loop over i, j, k (vectorized over k) */
    xorq    %rdi, %rdi            /* i = 0 */
loop_i_ap:
    cmpq    %rbx, %rdi
    jge     ap_done

    xorq    %rsi, %rsi            /* j = 0 */
loop_j_ap:
    cmpq    %rbp, %rsi
    jge     next_i_ap

    /* Vectorized k-loop: process 4 doubles at a time */
    xorq    %rdx, %rdx            /* k = 0 */
loop_k_ap_vec:
    leaq    4(%rdx), %rax
    cmpq    %r12, %rax
    jg      loop_k_ap_scalar

    /* Compute base index for k */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %rcx            /* base_idx */

    /* Load p[base_idx : base_idx+3] */
    vmovupd (%r11,%rcx,8), %ymm0  /* p_center[4] */

    /* Ap = 6 * p_center */
    vmulpd  .LC6_4(%rip), %ymm0, %ymm1   /* 6.0 * p_center */

    /* i-1 neighbor */
    testq   %rdi, %rdi
    jz      skip_im1_ap_vec
    movq    %rdi, %rax
    decq    %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovupd (%r11,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
skip_im1_ap_vec:

    /* i+1 neighbor */
    movq    %rdi, %rax
    incq    %rax
    cmpq    %rbx, %rax
    jge     skip_ip1_ap_vec
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovupd (%r11,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
skip_ip1_ap_vec:

    /* j-1 neighbor */
    testq   %rsi, %rsi
    jz      skip_jm1_ap_vec
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    -1(%rsi), %r8
    addq    %r8, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovupd (%r11,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
skip_jm1_ap_vec:

    /* j+1 neighbor */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    1(%rsi), %r8
    addq    %r8, %rax
    cmpq    %rbp, %r8
    jge     skip_jp1_ap_vec
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovupd (%r11,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
skip_jp1_ap_vec:

    /* k-1 neighbor */
    testq   %rdx, %rdx
    jz      skip_km1_ap_vec
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    leaq    -1(%rdx), %r8
    addq    %r8, %rax
    vmovupd (%r11,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
skip_km1_ap_vec:

    /* k+1 neighbor */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    leaq    1(%rdx), %r8
    addq    %r8, %rax
    cmpq    %r12, %r8
    jge     skip_kp1_ap_vec
    vmovupd (%r11,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
skip_kp1_ap_vec:

    /* Store Ap */
    vmovupd %ymm1, (%r10,%rcx,8)

    addq    $4, %rdx              /* k += 4 */
    jmp     loop_k_ap_vec

loop_k_ap_scalar:
    /* Scalar cleanup for remaining k */
    cmpq    %r12, %rdx
    jge     next_j_ap

    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %rcx

    vmovsd  (%r11,%rcx,8), %xmm0
    vmulsd  .LC6(%rip), %xmm0, %xmm1

    testq   %rdi, %rdi
    jz      skip_im1_ap_sc
    movq    %rdi, %rax
    decq    %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%r11,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_im1_ap_sc:

    movq    %rdi, %rax
    incq    %rax
    cmpq    %rbx, %rax
    jge     skip_ip1_ap_sc
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%r11,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_ip1_ap_sc:

    testq   %rsi, %rsi
    jz      skip_jm1_ap_sc
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    -1(%rsi), %r8
    addq    %r8, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%r11,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_jm1_ap_sc:

    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    1(%rsi), %r8
    addq    %r8, %rax
    cmpq    %rbp, %r8
    jge     skip_jp1_ap_sc
    imulq   %r12, %rax
    addq    %rdx, %rax
    vmovsd  (%r11,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_jp1_ap_sc:

    testq   %rdx, %rdx
    jz      skip_km1_ap_sc
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    leaq    -1(%rdx), %r8
    addq    %r8, %rax
    vmovsd  (%r11,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_km1_ap_sc:

    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rsi, %rax
    imulq   %r12, %rax
    leaq    1(%rdx), %r8
    addq    %r8, %rax
    cmpq    %r12, %r8
    jge     skip_kp1_ap_sc
    vmovsd  (%r11,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
skip_kp1_ap_sc:

    vmovsd  %xmm1, (%r10,%rcx,8)

    incq    %rdx
    jmp     loop_k_ap_scalar

next_j_ap:
    incq    %rsi
    jmp     loop_j_ap

next_i_ap:
    incq    %rdi
    jmp     loop_i_ap

ap_done:

    /* ----- pAp = p . Ap ----- */
    movq    %r11, %rdi            /* p */
    movq    %r10, %rsi            /* Ap */
    movq    24(%rsp), %rdx        /* N */
    call    dot_product           /* returns in xmm0 */
    vmovsd  %xmm0, 56(%rsp)       /* pAp */

    /* ----- alpha = rr_old / pAp ----- */
    vmovsd  48(%rsp), %xmm0       /* rr_old */
    vdivsd  56(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 64(%rsp)       /* alpha */

    /* ----- x = x + alpha * p ----- */
    /* r = r - alpha * Ap ----- */
    /* Vectorized over entire array */
    movq    24(%rsp), %rcx        /* N */
    xorq    %rax, %rax
    vmovsd  64(%rsp), %xmm3       /* alpha */
    vbroadcastsd %xmm3, %ymm3     /* alpha broadcast */
update_x_r_vec:
    leaq    4(%rax), %rdx
    cmpq    %rcx, %rdx
    jg      update_x_r_scalar

    /* x += alpha * p */
    vmovupd (%r11,%rax,8), %ymm0  /* p[4] */
    vmulpd  %ymm3, %ymm0, %ymm0   /* alpha * p */
    vmovupd 16(%rsp), %r8         /* x base */
    vaddpd  (%r8,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)

    /* r -= alpha * Ap */
    vmovupd (%r10,%rax,8), %ymm1  /* Ap[4] */
    vmulpd  %ymm3, %ymm1, %ymm1   /* alpha * Ap */
    vmovupd (%r14,%rax,8), %ymm2  /* r[4] */
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)

    addq    $4, %rax
    jmp     update_x_r_vec

update_x_r_scalar:
    cmpq    %rcx, %rax
    jge     update_done
    vmovsd  (%r11,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  16(%rsp), %r8
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)

    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r14,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)

    incq    %rax
    jmp     update_x_r_scalar

update_done:

    /* ----- rr_new = r.r ----- */
    movq    %r14, %rdi            /* r */
    movq    24(%rsp), %rdx        /* N */
    call    dot_product
    vmovsd  %xmm0, 72(%rsp)       /* rr_new */

    /* ----- Check if last iteration ----- */
    incq    %r13
    cmpq    %r13, %rcx            /* rcx still holds iters? No, rcx was overwritten. */
    /* We saved iters in stack? Let's reload. */
    movq    136(%rsp), %rax       /* iters from stack (original 7th arg) */
    cmpq    %rax, %r13
    jge     cg_end                /* if iter >= iters, done */

    /* ----- beta = rr_new / rr_old ----- */
    vmovsd  72(%rsp), %xmm0       /* rr_new */
    vdivsd  48(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 80(%rsp)       /* beta */

    /* ----- p = r + beta * p ----- */
    vmovsd  80(%rsp), %xmm3       /* beta */
    vbroadcastsd %xmm3, %ymm3
    movq    24(%rsp), %rcx
    xorq    %rax, %rax
update_p_vec:
    leaq    4(%rax), %rdx
    cmpq    %rcx, %rdx
    jg      update_p_scalar

    vmovupd (%r14,%rax,8), %ymm0  /* r[4] */
    vmovupd (%r11,%rax,8), %ymm1  /* p[4] */
    vmulpd  %ymm3, %ymm1, %ymm1   /* beta * p */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)

    addq    $4, %rax
    jmp     update_p_vec

update_p_scalar:
    cmpq    %rcx, %rax
    jge     p_update_done
    vmovsd  (%r14,%rax,8), %xmm0
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     update_p_scalar

p_update_done:

    /* ----- rr_old = rr_new ----- */
    vmovsd  72(%rsp), %xmm0
    vmovsd  %xmm0, 48(%rsp)

    jmp     cg_loop

cg_end:
    /* Return rr_old (final r.r) in xmm0 */
    vmovsd  48(%rsp), %xmm0

    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ===== Dot product function ===== */
/* Input: rdi = ptr a, rsi = ptr b, rdx = N */
/* Output: xmm0 = sum(a[i]*b[i]) */
/* Uses: ymm0-ymm5, rax, rcx */
.type dot_product, @function
.align 32
dot_product:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %rdi, %r14            /* a */
    movq    %rsi, %r13            /* b */
    movq    %rdx, %r12            /* N */

    vxorpd  %ymm0, %ymm0, %ymm0   /* sum4 = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* sum4_2 = 0 (for unrolling) */

    xorq    %rax, %rax
dot_vec_loop:
    leaq    8(%rax), %rcx
    cmpq    %r12, %rcx
    jg      dot_scalar_loop

    /* Load 4 from a and 4 from b */
    vmovupd (%r14,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%r14,%rax,8), %ymm2
    vmovupd 32(%r13,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $8, %rax
    jmp     dot_vec_loop

dot_scalar_loop:
    cmpq    %r12, %rax
    jge     dot_reduce

    vmovsd  (%r14,%rax,8), %xmm2
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     dot_scalar_loop

dot_reduce:
    /* Horizontal sum of ymm0 and ymm1 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* xmm0[0] = sum */

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ===== Constants ===== */
.section .rodata
.align 32
.LC6:
    .double 6.0
.LC6_4:
    .double 6.0, 6.0, 6.0, 6.0

.size cg, .-cg
.size dot_product, .-dot_product
