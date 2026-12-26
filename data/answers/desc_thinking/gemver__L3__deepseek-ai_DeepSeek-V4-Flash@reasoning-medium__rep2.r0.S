/* gemver.s */
    .text
    .globl gemver

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    movq    %rdi, 0(%rsp)
    movsd   %xmm0, 80(%rsp)
    movsd   %xmm1, 88(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8, 32(%rsp)
    movq    %r9, 40(%rsp)
    movq    152(%rsp), %rax
    movq    %rax, 48(%rsp)
    movq    160(%rsp), %rax
    movq    %rax, 56(%rsp)
    movq    168(%rsp), %rax
    movq    %rax, 64(%rsp)
    movq    176(%rsp), %rax
    movq    %rax, 72(%rsp)

    movq    0(%rsp), %r10
    movq    8(%rsp), %r11
    movq    16(%rsp), %r12
    movq    24(%rsp), %r13
    movq    32(%rsp), %r14
    movq    40(%rsp), %r15

    /* ---- Phase 1: A update ---- */
    xorl    %eax, %eax
.LA_outer:
    cmpq    %r10, %rax
    jge     .LA_done
    movq    %r10, %rcx
    imulq   %rax, %rcx
    leaq    (%r11,%rcx,8), %rcx

    movsd   (%r12,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movsd   (%r14,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %r10, %rsi
    andq    $-4, %rsi
    xorl    %edx, %edx
.LA_vec_loop:
    cmpq    %rsi, %rdx
    jge     .LA_scalar_loop
    vmovupd (%r13,%rdx,8), %ymm2
    vmovupd (%r15,%rdx,8), %ymm3
    vmovupd (%rcx,%rdx,8), %ymm4
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .LA_vec_loop

.LA_scalar_loop:
    cmpq    %r10, %rdx
    jge     .LA_next_i
    movsd   (%r13,%rdx,8), %xmm2
    movsd   (%r15,%rdx,8), %xmm3
    movsd   (%rcx,%rdx,8), %xmm4
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .LA_scalar_loop

.LA_next_i:
    incq    %rax
    jmp     .LA_outer
.LA_done:

    /* ---- Phase 2: x update ---- */
    movq    56(%rsp), %r12         /* x */
    movq    64(%rsp), %r13         /* y */
    movq    72(%rsp), %r14         /* z */
    movq    8(%rsp), %r11          /* A */

    /* x += z */
    xorl    %eax, %eax
    movq    %r10, %rsi
    andq    $-4, %rsi
.Lxz_vec:
    cmpq    %rsi, %rax
    jge     .Lxz_scalar
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lxz_vec
.Lxz_scalar:
    cmpq    %r10, %rax
    jge     .Lxz_done
    movsd   (%r12,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .Lxz_scalar
.Lxz_done:

    /* x += beta * A^T * y */
    vbroadcastsd 88(%rsp), %ymm13
    movsd   88(%rsp), %xmm12

    xorl    %eax, %eax
.Lx_outer:
    cmpq    %r10, %rax
    jge     .Lx_done
    movsd   (%r13,%rax,8), %xmm15
    vbroadcastsd %xmm15, %ymm14

    movq    %r10, %rcx
    imulq   %rax, %rcx
    leaq    (%r11,%rcx,8), %rcx

    xorl    %edx, %edx
    movq    %r10, %rsi
    andq    $-4, %rsi
.Lx_inner_vec:
    cmpq    %rsi, %rdx
    jge     .Lx_inner_scalar
    vmovupd (%r12,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rdx,8)
    addq    $4, %rdx
    jmp     .Lx_inner_vec
.Lx_inner_scalar:
    cmpq    %r10, %rdx
    jge     .Lx_inner_done
    movsd   (%r12,%rdx,8), %xmm0
    movsd   (%rcx,%rdx,8), %xmm1
    mulsd   %xmm15, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rdx,8)
    incq    %rdx
    jmp     .Lx_inner_scalar
.Lx_inner_done:
    incq    %rax
    jmp     .Lx_outer
.Lx_done:

    /* ---- Phase 3: w update ---- */
    movq    48(%rsp), %r12         /* w */
    movq    56(%rsp), %r13         /* x (updated) */
    movq    8(%rsp), %r11          /* A */

    xorl    %eax, %eax
.Lw_outer:
    cmpq    %r10, %rax
    jge     .Lw_done

    movq    %r10, %rcx
    imulq   %rax, %rcx
    leaq    (%r11,%rcx,8), %rcx    /* row pointer */

    /* vectorised dot product for j = 0 .. n_vec-1 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
    movq    %r10, %rsi
    andq    $-4, %rsi
.Lw_vec:
    cmpq    %rsi, %rdx
    jge     .Lw_reduce
    vmovupd (%rcx,%rdx,8), %ymm1
    vmovupd (%r13,%rdx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    jmp     .Lw_vec

.Lw_reduce:
    /* reduce ymm0 to scalar sum */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x01, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    /* xmm0[0] = sum vector part */

    /* scalar remainder */
.Lw_scalar_rem:
    cmpq    %r10, %rdx
    jge     .Lw_apply
    movsd   (%rcx,%rdx,8), %xmm1
    mulsd   (%r13,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lw_scalar_rem

.Lw_apply:
    /* w[i] += alpha * sum */
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   (%r12,%rax,8), %xmm0
    movsd   %xmm0, (%r12,%rax,8)

    incq    %rax
    jmp     .Lw_outer
.Lw_done:

    /* restore and return */
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
