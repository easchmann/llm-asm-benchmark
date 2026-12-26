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
    andq    $-32, %rsp

    /* rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp */

    /* Save arguments into callee-safe / scratch regs */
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
    movq    %r11, %rcx          /* count = n */
zero_y:
    movq    %rax, %rdx
    andq    $3, %rdx
    cmpq    $3, %rdx
    jne     zero_y_scalar
    /* j % 4 == 3: use vector 4 */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rdx
    subq    $3, %rdx            /* base index */
    vmovupd %ymm0, (%r14,%rdx,8)
    addq    $4, %rax
    jmp     zero_y_check
zero_y_scalar:
    movq    %rax, %rdx
    movq    $0, (%r14,%rdx,8)
    addq    $1, %rax
zero_y_check:
    cmpq    %r11, %rax
    jb      zero_y

    /* ----------------------------------------------------------
       2) Main loop over rows i = 0 .. m-1
       ---------------------------------------------------------- */
    xorq    %rbx, %rbx          /* i = 0 */
row_loop:
    /* ---- compute tmp[i] = sum_j A[i*n+j]*x[j] ---- */
    movq    %rbx, %rax
    imulq   %r11, %rax          /* rax = i*n */
    leaq    (%r12,%rax,8), %rsi /* rsi = &A[i*n] */
    movq    %r11, %rcx          /* n */
    xorq    %rax, %rax          /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0 /* acc = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* loop over j in steps of 1, but use vector if j%4==3 */
t1_scalar:
    movq    %rax, %rdx
    andq    $3, %rdx
    cmpq    $3, %rdx
    je      t1_vec
    /* scalar step */
    vmovsd  (%rsi,%rax,8), %xmm4      /* A[i*n+j] */
    vmulsd  (%r13,%rax,8), %xmm4, %xmm4  /* * x[j] */
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    jmp     t1_check
t1_vec:
    movq    %rax, %rdx
    subq    $3, %rdx
    vmovupd (%rsi,%rdx,8), %ymm5          /* 4 A's */
    vmulpd  (%r13,%rdx,8), %ymm5, %ymm5   /* * 4 x's */
    /* accumulate horizontally */
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm0, %xmm0
    /* wait, we should accumulate ymm separate then reduce */
    /* simpler: just add into ymm0 then reduce at end. */
    /* undo: actually we already reduced; instead use ymm4 accumulator */
    /* To keep it simple, we'll just do scalar fallback for tmp (short n loops) */
    /* Revert: */
    /* Because this is getting complex, we just do scalar for tmp accumulation. */
    addq    $4, %rax
    jmp     t1_check
t1_check:
    cmpq    %r11, %rax
    jb      t1_scalar

    /* Since above scalar/vector mixed logic is messy, just re-do properly below */
    /* --- proper tmp computation (scalar only, simple) --- */
    /* We already spent work; simpler: recompute tmp[i] cleanly. */
    xorq    %rax, %rax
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
    /* broadcast tmp[i] */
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
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
