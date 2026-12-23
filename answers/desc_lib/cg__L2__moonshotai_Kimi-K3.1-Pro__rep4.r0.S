    .section .rodata
    .p2align 3
.Lcg_six:
    .double 6.0

    .text

/*
 * Compute dst = A * src.
 *
 * The macro uses the grid dimensions saved in cg's stack frame.  It advances
 * private copies of the source and destination pointers, one point at a time.
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0, xmm1.
 */
    .macro CG_APPLY_A src, dst
    movq    \src, %rsi
    movq    \dst, %rdi

    movq    -56(%rbp), %r10       /* ny */
    imulq   -64(%rbp), %r10       /* ny * nz */
    shlq    $3, %r10              /* bytes per i-plane */
    movq    -64(%rbp), %r11
    shlq    $3, %r11              /* bytes per j-row */

    xorl    %r8d, %r8d            /* i */
.Lcg_a_i\@:
    cmpq    -48(%rbp), %r8
    jge     .Lcg_a_done\@
    xorl    %r9d, %r9d            /* j */

.Lcg_a_j\@:
    cmpq    -56(%rbp), %r9
    jge     .Lcg_a_next_i\@
    xorl    %ecx, %ecx            /* k */

.Lcg_a_k\@:
    cmpq    -64(%rbp), %rcx
    jge     .Lcg_a_next_j\@

    vmovsd  (%rsi), %xmm0
    vmulsd  .Lcg_six(%rip), %xmm0, %xmm0

    /* u(i-1,j,k) */
    testq   %r8, %r8
    je      .Lcg_a_no_im\@
    movq    %rsi, %rax
    subq    %r10, %rax
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lcg_a_no_im\@:

    /* u(i+1,j,k) */
    leaq    1(%r8), %rax
    cmpq    -48(%rbp), %rax
    jge     .Lcg_a_no_ip\@
    vmovsd  (%rsi,%r10), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lcg_a_no_ip\@:

    /* u(i,j-1,k) */
    testq   %r9, %r9
    je      .Lcg_a_no_jm\@
    movq    %rsi, %rax
    subq    %r11, %rax
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lcg_a_no_jm\@:

    /* u(i,j+1,k) */
    leaq    1(%r9), %rax
    cmpq    -56(%rbp), %rax
    jge     .Lcg_a_no_jp\@
    vmovsd  (%rsi,%r11), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lcg_a_no_jp\@:

    /* u(i,j,k-1) */
    testq   %rcx, %rcx
    je      .Lcg_a_no_km\@
    vmovsd  -8(%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lcg_a_no_km\@:

    /* u(i,j,k+1) */
    leaq    1(%rcx), %rax
    cmpq    -64(%rbp), %rax
    jge     .Lcg_a_no_kp\@
    vmovsd  8(%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lcg_a_no_kp\@:

    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rcx
    jmp     .Lcg_a_k\@

.Lcg_a_next_j\@:
    incq    %r9
    jmp     .Lcg_a_j\@

.Lcg_a_next_i\@:
    incq    %r8
    jmp     .Lcg_a_i\@

.Lcg_a_done\@:
    .endm

    .p2align 4
    .globl  cg
    .type   cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    /*
     * Frame locals:
     *   -48: nx       -56: ny       -64: nz
     *   -72: p        -80: q = A*p  -88: current rr
     *   -96: new rr  -104: alpha/beta
     */
    movq    %rdi, -48(%rbp)
    movq    %rsi, -56(%rbp)
    movq    %rdx, -64(%rbp)
    movq    %rcx, %r13            /* iterations remaining */
    movq    %r8, %r14             /* b */
    movq    %r9, %r15             /* x */
    movq    16(%rbp), %rbx        /* r = work */

    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, %r12            /* N = nx*ny*nz */

    leaq    (%rbx,%rax,8), %rcx
    movq    %rcx, -72(%rbp)       /* p = work + N */
    leaq    (%rcx,%rax,8), %rdx
    movq    %rdx, -80(%rbp)       /* q = work + 2*N */

    /* q = A*x */
    CG_APPLY_A %r15, -80(%rbp)

    /*
     * r = b - q, p = r, and rr = r^T*r.
     * Four elements per vector iteration, followed by a scalar tail.
     */
    movq    -80(%rbp), %rsi
    movq    -72(%rbp), %rdi
    movq    %r12, %rdx
    shlq    $3, %rdx              /* N bytes */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

.Lcg_init_vec:
    leaq    32(%rax), %rcx
    cmpq    %rdx, %rcx
    ja      .Lcg_init_reduce

    vmovupd (%r14,%rax), %ymm1
    vsubpd  (%rsi,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rax)
    vmovupd %ymm1, (%rdi,%rax)
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $32, %rax
    jmp     .Lcg_init_vec

.Lcg_init_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lcg_init_tail:
    cmpq    %rdx, %rax
    jae     .Lcg_init_done

    vmovsd  (%r14,%rax), %xmm1
    vsubsd  (%rsi,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax)
    vmovsd  %xmm1, (%rdi,%rax)
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rax
    jmp     .Lcg_init_tail

.Lcg_init_done:
    vmovsd  %xmm0, -88(%rbp)
    testq   %r13, %r13
    je      .Lcg_return_rr

    .p2align 4
.Lcg_iteration:
    /* q = A*p */
    CG_APPLY_A -72(%rbp), -80(%rbp)

    /* denominator = p^T*q */
    movq    -72(%rbp), %rsi
    movq    -80(%rbp), %rdi
    movq    %r12, %rdx
    shlq    $3, %rdx
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

.Lcg_dot_vec:
    leaq    32(%rax), %rcx
    cmpq    %rdx, %rcx
    ja      .Lcg_dot_reduce

    vmovupd (%rsi,%rax), %ymm1
    vmulpd  (%rdi,%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rax
    jmp     .Lcg_dot_vec

.Lcg_dot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lcg_dot_tail:
    cmpq    %rdx, %rax
    jae     .Lcg_dot_done

    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  (%rdi,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    jmp     .Lcg_dot_tail

.Lcg_dot_done:
    /* alpha = rr / denominator */
    vmovsd  -88(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, -104(%rbp)

    /*
     * x += alpha*p
     * r -= alpha*q
     * new_rr = r^T*r
     */
    vbroadcastsd -104(%rbp), %ymm4
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

.Lcg_update_vec:
    leaq    32(%rax), %rcx
    cmpq    %rdx, %rcx
    ja      .Lcg_update_reduce

    vmovupd (%rsi,%rax), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  (%r15,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%rax)

    vmovupd (%rdi,%rax), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rbx,%rax), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax)

    vmulpd  %ymm3, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $32, %rax
    jmp     .Lcg_update_vec

.Lcg_update_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lcg_update_tail:
    cmpq    %rdx, %rax
    jae     .Lcg_update_done

    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  -104(%rbp), %xmm1, %xmm1
    vaddsd  (%r15,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rax)

    vmovsd  (%rdi,%rax), %xmm2
    vmulsd  -104(%rbp), %xmm2, %xmm2
    vmovsd  (%rbx,%rax), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rax)

    vmulsd  %xmm3, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rax
    jmp     .Lcg_update_tail

.Lcg_update_done:
    vmovsd  %xmm0, -96(%rbp)

    decq    %r13
    je      .Lcg_return_new_rr

    /* beta = new_rr / old_rr */
    vmovsd  -96(%rbp), %xmm0
    vdivsd  -88(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -104(%rbp)

    /* p = r + beta*p */
    vbroadcastsd -104(%rbp), %ymm4
    xorl    %eax, %eax

.Lcg_p_vec:
    leaq    32(%rax), %rcx
    cmpq    %rdx, %rcx
    ja      .Lcg_p_tail

    vmovupd (%rsi,%rax), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  (%rbx,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax)

    addq    $32, %rax
    jmp     .Lcg_p_vec

.Lcg_p_tail:
    cmpq    %rdx, %rax
    jae     .Lcg_p_done

    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  -104(%rbp), %xmm1, %xmm1
    vaddsd  (%rbx,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax)

    addq    $8, %rax
    jmp     .Lcg_p_tail

.Lcg_p_done:
    vmovsd  -96(%rbp), %xmm0
    vmovsd  %xmm0, -88(%rbp)
    jmp     .Lcg_iteration

.Lcg_return_new_rr:
    vmovsd  -96(%rbp), %xmm0
    jmp     .Lcg_epilogue

.Lcg_return_rr:
    vmovsd  -88(%rbp), %xmm0

.Lcg_epilogue:
    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
