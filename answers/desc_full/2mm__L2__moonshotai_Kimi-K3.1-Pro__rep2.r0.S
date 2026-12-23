.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    /* Local stack slots:
         0(%rsp): B base
         8(%rsp): C base
        16(%rsp): D base
        24(%rsp): nj * 8
        32(%rsp): nl * 8
        40(%rsp): original tmp base
    */

    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* current tmp row */
    movq    %r8, 40(%rsp)

    movq    16(%rbp), %rax          /* B */
    movq    %rax, 0(%rsp)
    movq    24(%rbp), %rax          /* C */
    movq    %rax, 8(%rsp)
    movq    32(%rbp), %rax          /* D */
    movq    %rax, 16(%rsp)

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, 24(%rsp)

    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, 32(%rsp)

    vbroadcastsd %xmm0, %ymm14      /* alpha */
    vbroadcastsd %xmm1, %ymm15      /* beta */

    /*
       First phase: tmp = alpha * A * B.
       r9 points to the current A row, rbx to the current tmp row.
    */
    xorl    %r11d, %r11d

.L_ab_i:
    /* Zero the current tmp row. */
    movq    %r13, %rax
    andq    $-4, %rax
    leaq    (%rbx,%rax,8), %rdx
    movq    %rbx, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0

    cmpq    %rdx, %rsi
    je      .L_ab_zero_scalar_start

.L_ab_zero_vector:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    cmpq    %rdx, %rsi
    jne     .L_ab_zero_vector

.L_ab_zero_scalar_start:
    movq    24(%rsp), %rcx
    addq    %rbx, %rcx
    cmpq    %rcx, %rsi
    je      .L_ab_zero_done

.L_ab_zero_scalar:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    cmpq    %rcx, %rsi
    jne     .L_ab_zero_scalar

.L_ab_zero_done:
    xorl    %ecx, %ecx              /* k */
    movq    0(%rsp), %r10           /* current B row */

.L_ab_k:
    /* Broadcast alpha * A[i,k]. */
    vmovsd  (%r9,%rcx,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r10, %rsi              /* B cursor */
    movq    %rbx, %rdi              /* tmp cursor */

    movq    %r13, %rax
    andq    $-4, %rax
    leaq    (%rsi,%rax,8), %rdx

    cmpq    %rdx, %rsi
    je      .L_ab_scalar_start

.L_ab_vector:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    cmpq    %rdx, %rsi
    jne     .L_ab_vector

.L_ab_scalar_start:
    movq    24(%rsp), %r8
    addq    %r10, %r8
    cmpq    %r8, %rsi
    je      .L_ab_k_done

.L_ab_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    cmpq    %r8, %rsi
    jne     .L_ab_scalar

.L_ab_k_done:
    incq    %rcx
    addq    24(%rsp), %r10
    cmpq    %r14, %rcx
    jl      .L_ab_k

    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %r9               /* next A row */
    addq    24(%rsp), %rbx          /* next tmp row */

    incq    %r11
    cmpq    %r12, %r11
    jl      .L_ab_i

    /*
       Second phase: D = beta * D + tmp * C.
       rbx points to the current tmp row, r9 to the current D row.
    */
    movq    40(%rsp), %rbx
    movq    16(%rsp), %r9
    xorl    %r11d, %r11d

.L_d_i:
    movq    8(%rsp), %r10           /* reset to C base */

    /* Scale the current D row by beta. */
    movq    %r15, %rax
    andq    $-4, %rax
    leaq    (%r9,%rax,8), %rdx
    movq    %r9, %rsi

    cmpq    %rdx, %rsi
    je      .L_d_scale_scalar_start

.L_d_scale_vector:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    addq    $32, %rsi
    cmpq    %rdx, %rsi
    jne     .L_d_scale_vector

.L_d_scale_scalar_start:
    movq    32(%rsp), %rcx
    addq    %r9, %rcx
    cmpq    %rcx, %rsi
    je      .L_d_scale_done

.L_d_scale_scalar:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rsi
    cmpq    %rcx, %rsi
    jne     .L_d_scale_scalar

.L_d_scale_done:
    xorl    %ecx, %ecx              /* j */

.L_d_j:
    vbroadcastsd (%rbx,%rcx,8), %ymm0

    movq    %r10, %rsi              /* C cursor */
    movq    %r9, %rdi               /* D cursor */

    movq    %r15, %rax
    andq    $-4, %rax
    leaq    (%rsi,%rax,8), %rdx

    cmpq    %rdx, %rsi
    je      .L_d_scalar_start

.L_d_vector:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    cmpq    %rdx, %rsi
    jne     .L_d_vector

.L_d_scalar_start:
    movq    32(%rsp), %r8
    addq    %r10, %r8
    cmpq    %r8, %rsi
    je      .L_d_j_done

.L_d_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    cmpq    %r8, %rsi
    jne     .L_d_scalar

.L_d_j_done:
    incq    %rcx
    addq    32(%rsp), %r10          /* next C row */
    cmpq    %r13, %rcx
    jl      .L_d_j

    addq    24(%rsp), %rbx          /* next tmp row */
    addq    32(%rsp), %r9           /* next D row */

    incq    %r11
    cmpq    %r12, %r11
    jl      .L_d_i

    vzeroupper

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2

.section .note.GNU-stack,"",@progbits
