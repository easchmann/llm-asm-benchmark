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

    /* ----------------------------------------------------------
       1) Zero y[0..n)
       ---------------------------------------------------------- */
    xorq    %rax, %rax          /* j = 0 */
zero_y:
    movq    $0, (%r14,%rax,8)
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      zero_y

    /* ----------------------------------------------------------
       2) Main loop over rows i = 0 .. m-1
       ---------------------------------------------------------- */
    xorq    %rbx, %rbx          /* i = 0 */
row_loop:
    movq    %rbx, %rax
    imulq   %r11, %rax          /* rax = i*n */
    leaq    (%r12,%rax,8), %rsi /* rsi = &A[i*n] */
    xorq    %rax, %rax          /* j = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
t1_clean:
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  (%r13,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      t1_clean
    vmovsd  %xmm0, (%r15,%rbx,8)   /* tmp[i] = xmm0 */

    /* ---- y[j] += A[i*n+j] * tmp[i] for all j ---- */
    vbroadcastsd (%r15,%rbx,8), %ymm1
    xorq    %rax, %rax              /* j = 0 */
y2_loop:
    movq    %rax, %rdx
    andq    $3, %rdx
    cmpq    $3, %rdx
    je      y2_vec
    /* scalar */
    vmovsd  (%rsi,%rax,8), %xmm2          /* A */
    vmulsd  %xmm1, %xmm2, %xmm2          /* * tmp[i] */
    vaddsd  (%r14,%rax,8), %xmm2, %xmm2  /* + y[j] */
    vmovsd  %xmm2, (%r14,%rax,8)
    addq    $1, %rax
    jmp     y2_check
y2_vec:
    movq    %rax, %rdx
    subq    $3, %rdx
    vmovupd (%rsi,%rdx,8), %ymm2          /* A row */
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14,%rdx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rdx,8)
    addq    $4, %rax
y2_check:
    cmpq    %r11, %rax
    jb      y2_loop

    /* next row */
    addq    $1, %rbx
    cmpq    %r10, %rbx
    jb      row_loop

    vzeroupper

    /* restore */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
