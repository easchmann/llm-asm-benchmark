    .section .rodata
    .p2align 3
.Lcg_six:
    .double 6.0

    .text

/*
 * Apply the stencil.
 *   rdi = u
 *   rsi = v
 *   rbp = frame pointer, with dimensions and strides in locals
 *   xmm2 = 6.0
 * Clobbers rax, r8-r11 and xmm0-xmm1.
 */
    .macro APPLY tag
    xorl    %r8d, %r8d              /* i */
    xorl    %r11d, %r11d            /* c */
.Lcg_apply_i_\tag:
    xorl    %r9d, %r9d              /* j */
.Lcg_apply_j_\tag:
    xorl    %r10d, %r10d            /* k */
.Lcg_apply_k_\tag:
    movsd   (%rdi,%r11,8), %xmm0
    mulsd   %xmm2, %xmm0

    testq   %r8, %r8
    jz      .Lcg_apply_no_im_\tag
    movq    %r11, %rax
    subq    -88(%rbp), %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_apply_no_im_\tag:

    movq    -48(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     .Lcg_apply_no_ip_\tag
    movq    %r11, %rax
    addq    -88(%rbp), %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_apply_no_ip_\tag:

    testq   %r9, %r9
    jz      .Lcg_apply_no_jm_\tag
    movq    %r11, %rax
    subq    -64(%rbp), %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_apply_no_jm_\tag:

    movq    -56(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r9
    jge     .Lcg_apply_no_jp_\tag
    movq    %r11, %rax
    addq    -64(%rbp), %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_apply_no_jp_\tag:

    testq   %r10, %r10
    jz      .Lcg_apply_no_km_\tag
    leaq    -1(%r11), %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_apply_no_km_\tag:

    movq    -64(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     .Lcg_apply_no_kp_\tag
    leaq    1(%r11), %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_apply_no_kp_\tag:

    movsd   %xmm0, (%rsi,%r11,8)
    incq    %r11
    incq    %r10
    cmpq    -64(%rbp), %r10
    jl      .Lcg_apply_k_\tag

    incq    %r9
    cmpq    -56(%rbp), %r9
    jl      .Lcg_apply_j_\tag

    incq    %r8
    cmpq    -48(%rbp), %r8
    jl      .Lcg_apply_i_\tag
    .endm

    .p2align 4
    .globl cg
    .type cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    /* Locals relative to rbp:
       -48: nx, -56: ny, -64: nz, -72: iters
       -80: b, -88: ny*nz, -96: iteration counter. */
    movq    %rdi, -48(%rbp)
    movq    %rsi, -56(%rbp)
    movq    %rdx, -64(%rbp)
    movq    %rcx, -72(%rbp)
    movq    %r8, -80(%rbp)
    movq    %r9, %r15             /* x */

    movq    %rdi, %rbx            /* n = nx*ny*nz */
    imulq   %rsi, %rbx
    imulq   %rdx, %rbx

    movq    %rsi, %rax            /* plane stride = ny*nz */
    imulq   %rdx, %rax
    movq    %rax, -88(%rbp)

    movq    16(%rbp), %r12        /* r = work */
    leaq    (%r12,%rbx,8), %r13   /* p = work+n */
    leaq    (%r13,%rbx,8), %r14   /* q = work+2*n */

    movsd   .Lcg_six(%rip), %xmm2

    /* apply(nx,ny,nz,x,q) */
    movq    %r15, %rdi
    movq    %r14, %rsi
    APPLY   initial

    /* r[i] = b[i]-q[i]; p[i] = r[i] */
    movq    -80(%rbp), %rdx
    xorl    %eax, %eax
.Lcg_initialize:
    movsd   (%rdx,%rax,8), %xmm0
    subsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r12,%rax,8)
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lcg_initialize

    /* rr = dot(n,r,r), kept in xmm15 */
    pxor    %xmm15, %xmm15
    xorl    %eax, %eax
.Lcg_initial_dot:
    movsd   (%r12,%rax,8), %xmm0
    mulsd   (%r12,%rax,8), %xmm0
    addsd   %xmm0, %xmm15
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lcg_initial_dot

    movq    $0, -96(%rbp)
    cmpq    $0, -72(%rbp)
    je      .Lcg_done

.Lcg_iteration:
    /* apply(nx,ny,nz,p,q) */
    movq    %r13, %rdi
    movq    %r14, %rsi
    APPLY   iteration

    /* denominator = dot(n,p,q), in xmm1 */
    pxor    %xmm1, %xmm1
    xorl    %eax, %eax
.Lcg_pq_dot:
    movsd   (%r13,%rax,8), %xmm0
    mulsd   (%r14,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lcg_pq_dot

    /* alpha = rr/denominator, kept in xmm14 */
    movapd  %xmm15, %xmm14
    divsd   %xmm1, %xmm14

    /* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
    xorl    %eax, %eax
.Lcg_update_xr:
    movsd   (%r15,%rax,8), %xmm0
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rax,8)

    movsd   (%r12,%rax,8), %xmm0
    movsd   (%r14,%rax,8), %xmm1
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rax,8)

    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lcg_update_xr

    /* rr_new = dot(n,r,r), in xmm13 */
    pxor    %xmm13, %xmm13
    xorl    %eax, %eax
.Lcg_new_rr_dot:
    movsd   (%r12,%rax,8), %xmm0
    mulsd   (%r12,%rax,8), %xmm0
    addsd   %xmm0, %xmm13
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lcg_new_rr_dot

    /* beta = rr_new/rr in xmm14; rr = rr_new */
    movapd  %xmm13, %xmm14
    divsd   %xmm15, %xmm14
    movapd  %xmm13, %xmm15

    /* p[i] = r[i] + beta*p[i] */
    xorl    %eax, %eax
.Lcg_update_p:
    movsd   (%r12,%rax,8), %xmm0
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lcg_update_p

    incq    -96(%rbp)
    movq    -96(%rbp), %rax
    cmpq    -72(%rbp), %rax
    jb      .Lcg_iteration

.Lcg_done:
    movapd  %xmm15, %xmm0

    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
