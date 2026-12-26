    .set L_N,       0
    .set L_P,       8
    .set L_Q,      16
    .set L_ITERS,  24
    .set L_RR,     32
    .set L_SRC,    40
    .set L_DST,    48
    .set L_PLANE,  56
    .set L_I,      64
    .set L_J,      72

/*
 * Compute dst = A(src).
 *
 * r12 = nx, r13 = ny, r14 = nz.
 * L_PLANE contains ny*nz*sizeof(double).
 *
 * For a fixed (i,j), the four out-of-plane neighbor pointers are made valid
 * even on boundaries by substituting the current row for a missing neighbor.
 * Increasing the diagonal by one for each such substitution gives the same
 * mathematical result. The in-row neighbors are then handled separately.
 */
    .macro APPLY_STENCIL src, dst
    movq    \src, L_SRC(%rsp)
    movq    \dst, L_DST(%rsp)
    movq    $0, L_I(%rsp)

.Lcg_as_i_loop\@:
    movq    $0, L_J(%rsp)

.Lcg_as_j_loop\@:
    movq    L_SRC(%rsp), %r8       /* current source row */
    movq    L_DST(%rsp), %r9       /* current destination row */
    movq    %r8, %r10              /* i-1 row */
    movq    %r8, %r11              /* i+1 row */
    movq    %r8, %rsi              /* j-1 row */
    movq    %r8, %rdi              /* j+1 row */
    movl    $6, %edx               /* adjusted diagonal */

    cmpq    $0, L_I(%rsp)
    je      .Lcg_as_no_im\@
    movq    L_PLANE(%rsp), %rax
    movq    %r8, %r10
    subq    %rax, %r10
    jmp     .Lcg_as_im_done\@
.Lcg_as_no_im\@:
    incl    %edx
.Lcg_as_im_done\@:

    movq    L_I(%rsp), %rax
    incq    %rax
    cmpq    %r12, %rax
    je      .Lcg_as_no_ip\@
    movq    L_PLANE(%rsp), %rax
    movq    %r8, %r11
    addq    %rax, %r11
    jmp     .Lcg_as_ip_done\@
.Lcg_as_no_ip\@:
    incl    %edx
.Lcg_as_ip_done\@:

    cmpq    $0, L_J(%rsp)
    je      .Lcg_as_no_jm\@
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %r8, %rsi
    subq    %rax, %rsi
    jmp     .Lcg_as_jm_done\@
.Lcg_as_no_jm\@:
    incl    %edx
.Lcg_as_jm_done\@:

    movq    L_J(%rsp), %rax
    incq    %rax
    cmpq    %r13, %rax
    je      .Lcg_as_no_jp\@
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %r8, %rdi
    addq    %rax, %rdi
    jmp     .Lcg_as_jp_done\@
.Lcg_as_no_jp\@:
    incl    %edx
.Lcg_as_jp_done\@:

    leaq    .Lcg_diag_table(%rip), %rax
    vmovsd  (%rax,%rdx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    /* Form the diagonal and the four out-of-plane neighbor terms. */
    movq    %r14, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx

.Lcg_as_base_vec_test\@:
    cmpq    %rax, %rcx
    jae     .Lcg_as_base_tail_test\@
    vmovupd (%r8,%rcx,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vsubpd  (%r10,%rcx,8), %ymm0, %ymm0
    vsubpd  (%r11,%rcx,8), %ymm0, %ymm0
    vsubpd  (%rsi,%rcx,8), %ymm0, %ymm0
    vsubpd  (%rdi,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lcg_as_base_vec_test\@

.Lcg_as_base_tail_test\@:
    cmpq    %r14, %rcx
    jae     .Lcg_as_k_neighbors\@
    vmovsd  (%r8,%rcx,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vsubsd  (%r10,%rcx,8), %xmm0, %xmm0
    vsubsd  (%r11,%rcx,8), %xmm0, %xmm0
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vsubsd  (%rdi,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lcg_as_base_tail_test\@

.Lcg_as_k_neighbors\@:
    cmpq    $1, %r14
    je      .Lcg_as_row_done\@

    /* First point has only a right neighbor. */
    vmovsd  8(%r8), %xmm0
    vmovsd  (%r9), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

    /* Interior points have both in-row neighbors. */
    movq    %r14, %rdx
    subq    $2, %rdx               /* number of interior points */
    movl    $1, %ecx               /* k = 1 */

.Lcg_as_k_vec_test\@:
    cmpq    $4, %rdx
    jl      .Lcg_as_k_tail_test\@
    vmovupd -8(%r8,%rcx,8), %ymm0
    vaddpd  8(%r8,%rcx,8), %ymm0, %ymm0
    vmovupd (%r9,%rcx,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq    $4, %rcx
    subq    $4, %rdx
    jmp     .Lcg_as_k_vec_test\@

.Lcg_as_k_tail_test\@:
    testq   %rdx, %rdx
    jz      .Lcg_as_k_last\@
    vmovsd  -8(%r8,%rcx,8), %xmm0
    vaddsd  8(%r8,%rcx,8), %xmm0, %xmm0
    vmovsd  (%r9,%rcx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rcx,8)
    incq    %rcx
    decq    %rdx
    jmp     .Lcg_as_k_tail_test\@

.Lcg_as_k_last\@:
    /* Last point has only a left neighbor. */
    vmovsd  -16(%r8,%r14,8), %xmm0
    vmovsd  -8(%r9,%r14,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -8(%r9,%r14,8)

.Lcg_as_row_done\@:
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, L_SRC(%rsp)
    addq    %rax, L_DST(%rsp)

    incq    L_J(%rsp)
    movq    L_J(%rsp), %rax
    cmpq    %r13, %rax
    jb      .Lcg_as_j_loop\@

    incq    L_I(%rsp)
    movq    L_I(%rsp), %rax
    cmpq    %r12, %rax
    jb      .Lcg_as_i_loop\@
    .endm

    .section .rodata
    .p2align 3
.Lcg_diag_table:
    .double 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    .double 6.0, 7.0, 8.0, 9.0, 10.0

    .text
    .p2align 4
    .globl cg
    .type  cg, @function
cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    /* The seventh argument is at entry_rsp+8, hence 184(%rsp) here. */
    movq    184(%rsp), %rbx        /* work; also used for r */
    movq    %rdi, %r12             /* nx */
    movq    %rsi, %r13             /* ny */
    movq    %rdx, %r14             /* nz */
    movq    %rcx, L_ITERS(%rsp)
    movq    %r8, %rbp              /* b */
    movq    %r9, %r15              /* x */

    /* N = nx*ny*nz; r=work, p=work+N, q=work+2*N. */
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, L_N(%rsp)
    leaq    (%rbx,%rax,8), %rcx
    movq    %rcx, L_P(%rsp)
    leaq    (%rcx,%rax,8), %rcx
    movq    %rcx, L_Q(%rsp)

    movq    %r13, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    movq    %rax, L_PLANE(%rsp)

    /* q = A(x), using the initial x. */
    movq    L_Q(%rsp), %rdx
    APPLY_STENCIL %r15, %rdx

    /*
     * r = b-q, p = r, rr = r.r.
     */
    movq    L_N(%rsp), %rdx
    movq    %rdx, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx
    movq    %rbp, %r8              /* b */
    movq    L_Q(%rsp), %r9
    movq    %rbx, %r10             /* r */
    movq    L_P(%rsp), %r11
    vxorpd  %ymm4, %ymm4, %ymm4

.Lcg_init_vec_test:
    cmpq    %rax, %rcx
    jae     .Lcg_init_vec_done
    vmovupd (%r8,%rcx,8), %ymm0
    vsubpd  (%r9,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)
    vmovupd %ymm0, (%r11,%rcx,8)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Lcg_init_vec_test

.Lcg_init_vec_done:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Lcg_init_tail_test:
    cmpq    %rdx, %rcx
    jae     .Lcg_init_done
    vmovsd  (%r8,%rcx,8), %xmm0
    vsubsd  (%r9,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)
    vmovsd  %xmm0, (%r11,%rcx,8)
    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    incq    %rcx
    jmp     .Lcg_init_tail_test

.Lcg_init_done:
    vmovsd  %xmm4, L_RR(%rsp)

.Lcg_iter_test:
    cmpq    $0, L_ITERS(%rsp)
    je      .Lcg_return

    /* q = A(p). */
    movq    L_P(%rsp), %rsi
    movq    L_Q(%rsp), %rdx
    APPLY_STENCIL %rsi, %rdx

    /* Compute p.q. */
    movq    L_N(%rsp), %rdx
    movq    %rdx, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx
    movq    L_P(%rsp), %r8
    movq    L_Q(%rsp), %r9
    vxorpd  %ymm4, %ymm4, %ymm4

.Lcg_pq_vec_test:
    cmpq    %rax, %rcx
    jae     .Lcg_pq_vec_done
    vmovupd (%r8,%rcx,8), %ymm0
    vmulpd  (%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Lcg_pq_vec_test

.Lcg_pq_vec_done:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Lcg_pq_tail_test:
    cmpq    %rdx, %rcx
    jae     .Lcg_pq_done
    vmovsd  (%r8,%rcx,8), %xmm0
    vmulsd  (%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %rcx
    jmp     .Lcg_pq_tail_test

.Lcg_pq_done:
    /* alpha = rr/(p.q). */
    vmovsd  L_RR(%rsp), %xmm6
    vdivsd  %xmm4, %xmm6, %xmm6
    vbroadcastsd %xmm6, %ymm6

    /*
     * x += alpha*p
     * r -= alpha*q
     * rr_new = r.r
     */
    movq    L_N(%rsp), %rdx
    movq    %rdx, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx
    movq    L_P(%rsp), %r8
    movq    L_Q(%rsp), %r9
    vxorpd  %ymm7, %ymm7, %ymm7

.Lcg_update_vec_test:
    cmpq    %rax, %rcx
    jae     .Lcg_update_vec_done
    vmovupd (%r8,%rcx,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vaddpd  (%r15,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rcx,8)

    vmovupd (%r9,%rcx,8), %ymm1
    vmulpd  %ymm6, %ymm1, %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    vmulpd  %ymm2, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7

    addq    $4, %rcx
    jmp     .Lcg_update_vec_test

.Lcg_update_vec_done:
    vextractf128 $1, %ymm7, %xmm5
    vaddpd  %xmm5, %xmm7, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7

.Lcg_update_tail_test:
    cmpq    %rdx, %rcx
    jae     .Lcg_update_done
    vmovsd  (%r8,%rcx,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  (%r15,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rcx,8)

    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vmovsd  (%rbx,%rcx,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rcx,8)
    vmulsd  %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7

    incq    %rcx
    jmp     .Lcg_update_tail_test

.Lcg_update_done:
    /* beta = rr_new/rr; retain rr_new as the current rr. */
    vmovsd  L_RR(%rsp), %xmm0
    vdivsd  %xmm0, %xmm7, %xmm6
    vmovsd  %xmm7, L_RR(%rsp)
    vbroadcastsd %xmm6, %ymm6

    /* p = r + beta*p. */
    movq    L_N(%rsp), %rdx
    movq    %rdx, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx
    movq    L_P(%rsp), %r8

.Lcg_p_vec_test:
    cmpq    %rax, %rcx
    jae     .Lcg_p_tail_test
    vmovupd (%r8,%rcx,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vaddpd  (%rbx,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Lcg_p_vec_test

.Lcg_p_tail_test:
    cmpq    %rdx, %rcx
    jae     .Lcg_iter_done
    vmovsd  (%r8,%rcx,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  (%rbx,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lcg_p_tail_test

.Lcg_iter_done:
    subq    $1, L_ITERS(%rsp)
    jmp     .Lcg_iter_test

.Lcg_return:
    vmovsd  L_RR(%rsp), %xmm0
    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
