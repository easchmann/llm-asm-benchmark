    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp */

    movq    %rdx, %r12          /* r12 = A */
    movq    %rcx, %r13          /* r13 = x */
    movq    %r8,  %r14          /* r14 = y */
    movq    %r9,  %r15          /* r15 = tmp */
    movq    %rsi, %r11          /* r11 = n */
    movq    %rdi, %r10          /* r10 = m */

    /* 1) Zero y[0..n) */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
zero_y:
    vmovsd  %xmm0, (%r14,%rax,8)
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      zero_y

    /* 2) Main loop over rows i = 0 .. m-1 */
    xorq    %rbx, %rbx
row_loop:
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r12,%rax,8), %rdx

    /* tmp[i] = dot(row_i, x) */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
t1_loop:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%r13,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      t1_loop
    vmovsd  %xmm0, (%r15,%rbx,8)

    /* y += row_i * tmp[i] */
    vbroadcastsd (%r15,%rbx,8), %ymm1
    xorq    %rax, %rax
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      y2_tail
y2_vec:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     y2_vec

y2_tail:
    cmpq    %r11, %rax
    jae     next_row
y2_tail_loop:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      y2_tail_loop

next_row:
    addq    $1, %rbx
    cmpq    %r10, %rbx
    jb      row_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
