    .text
    .p2align 4

    /* Compute A(u) at one point.
       rax = i, rdx = j, rcx = k
       rdi = &u[i,j,k]
       Result is in xmm0. */
.macro CG_A_SCALAR
    vmovsd  (%rdi), %xmm0
    vmulsd  .Lcg_six4(%rip), %xmm0, %xmm0

    testq   %rax, %rax
    jz      1f
    movq    %r10, %r11
    negq    %r11
    vsubsd  (%rdi,%r11,1), %xmm0, %xmm0
1:
    leaq    -1(%r12), %r11
    cmpq    %r11, %rax
    jge     2f
    vsubsd  (%rdi,%r10,1), %xmm0, %xmm0
2:
    testq   %rdx, %rdx
    jz      3f
    movq    %r14, %r11
    shlq    $3, %r11
    negq    %r11
    vsubsd  (%rdi,%r11,1), %xmm0, %xmm0
3:
    leaq    -1(%r14), %r11
    cmpq    %r11, %rdx
    jge     4f
    movq    %r14, %r11
    shlq    $3, %r11
    vsubsd  (%rdi,%r11,1), %xmm0, %xmm0
4:
    testq   %rcx, %rcx
    jz      5f
    vsubsd  -8(%rdi), %xmm0, %xmm0
5:
    leaq    -1(%r14), %r11
    cmpq    %r11, %rcx
    jge     6f
    vsubsd  8(%rdi), %xmm0, %xmm0
6:
.endm

    /* Four consecutive points, all interior in the k direction.
       k is in [1,nz-2] for every lane.
       rdi = source point pointer.
       Result is in ymm0. */
.macro CG_A_VECTOR
    vmovupd (%rdi), %ymm0
    vmulpd  .Lcg_six4(%rip), %ymm0, %ymm0

    testq   %rax, %rax
    jz      1f
    movq    %r10, %r11
    negq    %r11
    vsubpd  (%rdi,%r11,1), %ymm0, %ymm0
1:
    leaq    -1(%r12), %r11
    cmpq    %r11, %rax
    jge     2f
    vsubpd  (%rdi,%r10,1), %ymm0, %ymm0
2:
    testq   %rdx, %rdx
    jz      3f
    movq    %r14, %r11
    shlq    $3, %r11
    negq    %r11
    vsubpd  (%rdi,%r11,1), %ymm0, %ymm0
3:
    leaq    -1(%r14), %r11
    cmpq    %r11, %rdx
    jge     4f
    movq    %r14, %r11
    shlq    $3, %r11
    vsubpd  (%rdi,%r11,1), %ymm0, %ymm0
4:
    vsubpd  -8(%rdi), %ymm0, %ymm0
    vsubpd  8(%rdi), %ymm0, %ymm0
.endm

    /* Reduce all four lanes of ymm2.  Result is in xmm2.
       Clobbers xmm3. */
.macro CG_HSUM
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.endm

    .globl cg
    .type  cg, @function
cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /*
      Stack locals:
        0(%rsp)   N = nx*ny*nz
        8(%rsp)   p pointer
       16(%rsp)   q pointer
       24(%rsp)   rr
       32(%rsp)   alpha
       40(%rsp)   iters
       48(%rsp)   beta
    */

    movq    %rdi, %r12              /* nx */
    movq    %rsi, %r13              /* ny */
    movq    %rdx, %r14              /* nz */
    movq    %rcx, 40(%rsp)          /* iters */
    movq    %r8, %rbx               /* b */
    movq    112(%rsp), %r8          /* work == r */

    movq    %r13, %r10
    imulq   %r14, %r10              /* ny*nz */
    movq    %r10, %r11
    imulq   %r12, %r11              /* N */
    movq    %r11, 0(%rsp)
    shlq    $3, %r10                /* plane stride in bytes */

    leaq    (%r8,%r11,8), %rax
    movq    %rax, 8(%rsp)           /* p = work + N */
    leaq    (%rax,%r11,8), %rax
    movq    %rax, 16(%rsp)          /* q = work + 2*N */

    /* r <- b - A(x), p <- r, rr <- r.r */
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r9, %rdi               /* x cursor */
    movq    %r8, %rsi               /* r cursor */
    movq    %rbx, %r15              /* b cursor */
    xorl    %eax, %eax              /* i */

.Lcg_init_i:
    xorl    %edx, %edx              /* j */

.Lcg_init_j:
    xorl    %ecx, %ecx              /* k */

    CG_A_SCALAR
    vmovsd  (%r15), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     /* b - A(x) */
    vmovsd  %xmm1, (%rsi)
    movq    %rsi, %r11
    subq    %r8, %r11
    addq    8(%rsp), %r11
    vmovsd  %xmm1, (%r11)           /* p */
    vmulsd  %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r15
    incq    %rcx

    cmpq    $1, %r14
    jbe     .Lcg_init_row_done

.Lcg_init_vec_test:
    leaq    4(%rcx), %r11
    cmpq    %r14, %r11
    jae     .Lcg_init_tail

    CG_A_VECTOR
    vmovupd (%r15), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    movq    %rsi, %r11
    subq    %r8, %r11
    addq    8(%rsp), %r11
    vmovupd %ymm1, (%r11)
    vmulpd  %ymm1, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r15
    addq    $4, %rcx
    jmp     .Lcg_init_vec_test

.Lcg_init_tail:
    cmpq    %r14, %rcx
    jae     .Lcg_init_row_done

    CG_A_SCALAR
    vmovsd  (%r15), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    movq    %rsi, %r11
    subq    %r8, %r11
    addq    8(%rsp), %r11
    vmovsd  %xmm1, (%r11)
    vmulsd  %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r15
    incq    %rcx
    jmp     .Lcg_init_tail

.Lcg_init_row_done:
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Lcg_init_j
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lcg_init_i

    CG_HSUM
    vmovsd  %xmm2, 24(%rsp)

    movq    40(%rsp), %r15
    testq   %r15, %r15
    jz      .Lcg_done

.Lcg_iter:
    /* q <- A(p), and simultaneously accumulate p.q in ymm2 */
    movq    8(%rsp), %rdi
    movq    16(%rsp), %rsi
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.Lcg_q_i:
    xorl    %edx, %edx

.Lcg_q_j:
    xorl    %ecx, %ecx

    CG_A_SCALAR
    vmovsd  %xmm0, (%rsi)
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdi
    addq    $8, %rsi
    incq    %rcx

    cmpq    $1, %r14
    jbe     .Lcg_q_row_done

.Lcg_q_vec_test:
    leaq    4(%rcx), %r11
    cmpq    %r14, %r11
    jae     .Lcg_q_tail

    CG_A_VECTOR
    vmovupd %ymm0, (%rsi)
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $4, %rcx
    jmp     .Lcg_q_vec_test

.Lcg_q_tail:
    cmpq    %r14, %rcx
    jae     .Lcg_q_row_done

    CG_A_SCALAR
    vmovsd  %xmm0, (%rsi)
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdi
    addq    $8, %rsi
    incq    %rcx
    jmp     .Lcg_q_tail

.Lcg_q_row_done:
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Lcg_q_j
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lcg_q_i

    CG_HSUM
    vmovsd  24(%rsp), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)         /* alpha */

    /* x <- x + alpha*p
       r <- r - alpha*q
       ymm2 accumulates rr_new */
    movq    %r9, %rdi               /* x */
    movq    %r8, %rsi               /* r */
    movq    8(%rsp), %rdx           /* p */
    movq    16(%rsp), %rcx          /* q */
    vbroadcastsd 32(%rsp), %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.Lcg_xr_vec_test:
    leaq    4(%rax), %r11
    cmpq    0(%rsp), %r11
    ja      .Lcg_xr_tail

    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd (%rdi,%rax,8), %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)

    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd (%rsi,%rax,8), %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)

    vmulpd  %ymm1, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lcg_xr_vec_test

.Lcg_xr_tail:
    cmpq    0(%rsp), %rax
    jae     .Lcg_xr_done

    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%rdi,%rax,8), %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)

    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    vmulsd  %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lcg_xr_tail

.Lcg_xr_done:
    CG_HSUM

    vmovsd  24(%rsp), %xmm0         /* old rr */
    vdivsd  %xmm0, %xmm2, %xmm3     /* beta = rr_new / rr */
    vmovsd  %xmm2, 24(%rsp)         /* rr <- rr_new */
    vmovsd  %xmm3, 48(%rsp)

    /* p <- r + beta*p */
    movq    8(%rsp), %rdx
    movq    %r8, %rsi
    vbroadcastsd 48(%rsp), %ymm1
    xorl    %eax, %eax

.Lcg_p_vec_test:
    leaq    4(%rax), %r11
    cmpq    0(%rsp), %r11
    ja      .Lcg_p_tail

    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rsi,%rax,8), %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lcg_p_vec_test

.Lcg_p_tail:
    cmpq    0(%rsp), %rax
    jae     .Lcg_p_done

    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lcg_p_tail

.Lcg_p_done:
    decq    %r15
    jne     .Lcg_iter

.Lcg_done:
    vmovsd  24(%rsp), %xmm0
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size cg, .-cg

    .section .rodata
    .p2align 5
.Lcg_six4:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
