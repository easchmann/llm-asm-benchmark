/* heat3d.S - Complete implementation */
    .text
    .globl heat3d

heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* align stack to 16 bytes */

    /* Save XMM6-XMM9 (callee-saved) */
    subq    $64, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %r13          /* tsteps */
    movq    %rsi, %r12          /* n */
    movq    %rdx, %r8           /* A pointer */
    movq    %rcx, %r9           /* B pointer */

    /* Precompute constants */
    movq    %r12, %rax
    leaq    -2(%r12), %r14      /* r14 = n-2 (loop bound) */

    /* row_stride = n * 8 */
    movq    %r12, %r15
    shlq    $3, %r15            /* r15 = n*8 (row_stride) */

    /* plane_stride = n * row_stride = n*n*8 */
    movq    %r12, %rax
    shlq    $3, %rax
    imulq   %r12, %rax
    movq    %rax, %rbp          /* rbp = n*n*8 (plane_stride) */

    /* Set up vector constants */
    movsd   .Lc125(%rip), %xmm6   /* 0.125 */
    movsd   .Lc2(%rip), %xmm7      /* 2.0 */
    vbroadcastsd %xmm6, %ymm8      /* ymm8 = {0.125,0.125,0.125,0.125} */
    vbroadcastsd %xmm7, %ymm9      /* ymm9 = {2.0,2.0,2.0,2.0} */

.Ltloop:
    cmpq    $0, %r13
    je      .Ldone

    /* ====== Pass 1: compute B from A ====== */
    movq    $1, %rax            /* i = 1 */
    movq    %r14, %r10          /* i_max = n-2 */

.Liloop1:
    cmpq    %r10, %rax
    jg      .Lpass2

    /* compute A_i = A + i*plane_stride */
    movq    %rax, %rcx
    imulq   %rbp, %rcx
    leaq    (%r8,%rcx), %r11    /* A_i base */

    /* A_{i-1} = A_i - plane_stride */
    movq    %r11, %r12          /* A_i */
    subq    %rbp, %r12          /* A_{i-1} */
    addq    %rbp, %r11          /* A_{i+1} */

    /* j loop */
    movq    $1, %rbx            /* j = 1 */

.Ljloop1:
    cmpq    %r10, %rbx
    jg      .Lnext_i1

    /* compute row offsets */
    movq    %rbx, %rcx
    imulq   %r15, %rcx          /* j * row_stride */

    /* Row pointers for i-1, i, i+1 at column j */
    leaq    (%r12,%rcx), %rsi   /* A_{i-1}[j] */
    leaq    (%r11,%rcx), %rdi   /* A_{i+1}[j] */
    leaq    -(%rbp,%rcx), %rax  /* A_i[j] = A_i + j*row_stride */

    /* Actually, correct: A_i base + j*row_stride */
    movq    %r11, %rax
    subq    %rbp, %rax          /* wait - this gives A_{i}? */
    /* Let's redo: r11 is A_{i+1}, r12 is A_{i-1} */
    movq    %r11, %rax
    subq    %rbp, %rax          /* A_i = A_{i+1} - plane_stride */
    leaq    (%rax,%rcx), %rax   /* A_i[j] */

    /* Also compute B row pointer */
    movq    %rbx, %rcx
    imulq   %r15, %rcx
    leaq    (%r9,%rcx), %rdx
    movq    %rax, %rcx          /* A_i[j] row */

    /* k loop: vector part */
    movq    $1, %rsi            /* k = 1 */
    movq    %r14, %rax
    subq    $3, %rax            /* max k for vector */
    cmpq    %rsi, %rax
    jl      .Lscalar1

.Lvector1:
    /* Load A_i[k..k+3] */
    vmovupd (%rcx,%rsi,8), %ymm0   /* A_i[k..k+3] */

    /* A_{i+1}[k] */
    vmovupd (%rdi,%rsi,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* A_{i-1}[k] */
    vmovupd (%rsi,%rsi,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2

    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1 row: A_i[j+1][k] */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r15, %rax
    leaq    (%rcx,%rax), %rsi
    vmovupd (%rsi,%rsi,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1 row: A_i[j-1][k] */
    movq    %rbx, %rax
    decq    %rax
    imulq   %r15, %rax
    leaq    (%rcx,%rax), %rsi
    vmovupd (%rsi,%rsi,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1: A_i[k+1] */
    leaq    8(%rcx,%rsi,8), %rsi
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1: A_i[k-1] */
    leaq    -8(%rcx,%rsi,8), %rsi
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* Add original A_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i][j][k] */
    leaq    (%rdx,%rsi,8), %rsi
    vmovupd %ymm1, (%rsi)

    /* Advance k */
    addq    $4, %rsi
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rsi, %rax
    jge     .Lvector1

.Lscalar1:
    /* scalar remainder for k */
    cmpq    %r14, %rsi
    jg      .Lnext_j1

.Lscalarloop1:
    /* Compute single element */
    movq    %rsi, %rax
    imulq   $8, %rax

    /* A_{i+1}[j][k] */
    movq    (%rdi,%rax), %xmm0
    /* A_i[j][k] */
    movq    (%rcx,%rax), %xmm1
    /* A_{i-1}[j][k] */
    movq    (%rsi,%rax), %xmm2

    subsd   %xmm1, %xmm0
    mulsd   %xmm6, %xmm0
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j+1 */
    movq    %rbx, %r11
    incq    %r11
    imulq   %r15, %r11
    leaq    (%rcx,%r11), %r11
    movq    (%r11,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j-1 */
    movq    %rbx, %r11
    decq    %r11
    imulq   %r15, %r11
    leaq    (%rcx,%r11), %r11
    movq    (%r11,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k+1 */
    movq    (%rcx,%rax), %xmm2
    movq    8(%rcx,%rax), %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm6, %xmm3
    addsd   %xmm3, %xmm0

    /* k-1 */
    movq    -8(%rcx,%rax), %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm6, %xmm3
    addsd   %xmm3, %xmm0

    /* add original A_i */
    addsd   %xmm1, %xmm0

    /* store to B */
    movq    %xmm0, (%rdx,%rax)

    /* increment k */
    incq    %rsi
    cmpq    %r14, %rsi
    jle     .Lscalarloop1

.Lnext_j1:
    incq    %rbx
    jmp     .Ljloop1

.Lnext_i1:
    incq    %rax
    jmp     .Liloop1

.Lpass2:
    /* ====== Pass 2: compute A from B ====== */
    /* Similar structure with A and B swapped */
    movq    $1, %rax            /* i = 1 */

.Liloop2:
    cmpq    %r14, %rax
    jg      .Ldec_t

    /* compute B_i = B + i*plane_stride */
    movq    %rax, %rcx
    imulq   %rbp, %rcx
    leaq    (%r9,%rcx), %r11    /* B_i base */
    subq    %rbp, %r11          /* B_{i-1} */
    addq    %rbp, %r11          /* B_{i+1} */

    /* j loop */
    movq    $1, %rbx

.Ljloop2:
    cmpq    %r14, %rbx
    jg      .Lnext_i2

    /* compute row offsets */
    movq    %rbx, %rcx
    imulq   %r15, %rcx

    /* B_{i-1}[j], B_i[j], B_{i+1}[j] */
    movq    %r11, %rsi
    subq    %rbp, %rsi          /* B_i */
    leaq    (%rsi,%rcx), %rsi
    leaq    -(%r11,%rcx), %rdi  /* B_{i-1} + j*row */
    leaq    (%r11,%rcx), %rax   /* B_{i+1} + j*row */

    /* k loop: vector */
    movq    $1, %rdx
    movq    %r14, %r10
    subq    $3, %r10
    cmpq    %rdx, %r10
    jl      .Lscalar2

.Lvector2:
    /* Load B_i[k..k+3] */
    vmovupd (%rsi,%rdx,8), %ymm0
    vmovupd (%rax,%rdx,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    vmovupd (%rdi,%rdx,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1 */
    movq    %rbx, %r10
    incq    %r10
    imulq   %r15, %r10
    leaq    (%rsi,%r10), %r10
    vmovupd (%r10,%rdx,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1 */
    movq    %rbx, %r10
    decq    %r10
    imulq   %r15, %r10
    leaq    (%rsi,%r10), %r10
    vmovupd (%r10,%rdx,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1 */
    leaq    8(%rsi,%rdx,8), %r10
    vmovupd (%r10), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1 */
    leaq    -8(%rsi,%rdx,8), %r10
    vmovupd (%r10), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* add original B_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* store to A */
    leaq    (%r8,%rdx,8), %r10
    vmovupd %ymm1, (%r10)

    addq    $4, %rdx
    movq    %r14, %r10
    subq    $3, %r10
    cmpq    %rdx, %r10
    jge     .Lvector2

.Lscalar2:
    /* scalar remainder */
    cmpq    %r14, %rdx
    jg      .Lnext_j2

.Lscalarloop2:
    movq    %rdx, %rax
    imulq   $8, %rax

    movq    (%rsi,%rax), %xmm0
    movq    (%rax,%rdi), %xmm2
    movq    (%rax,%rsi), %xmm1

    subsd   %xmm1, %xmm0
    mulsd   %xmm6, %xmm0
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j+1 */
    movq    %rbx, %r10
    incq    %r10
    imulq   %r15, %r10
    leaq    (%rsi,%r10), %r10
    movq    (%r10,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j-1 */
    movq    %rbx, %r10
    decq    %r10
    imulq   %r15, %r10
    leaq    (%rsi,%r10), %r10
    movq    (%r10,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k+1 */
    movq    8(%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k-1 */
    movq    -8(%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    addsd   %xmm1, %xmm0
    movq    %xmm0, (%r8,%rax)

    incq    %rdx
    cmpq    %r14, %rdx
    jle     .Lscalarloop2

.Lnext_j2:
    incq    %rbx
    jmp     .Ljloop2

.Lnext_i2:
    incq    %rax
    jmp     .Liloop2

.Ldec_t:
    decq    %r13
    jmp     .Ltloop

.Ldone:
    /* Restore XMM regs */
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    addq    $64, %rsp

    /* Restore callee-saved regs */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.Lc125:
    .double 0.125
.Lc2:
    .double 2.0
.section .note.GNU-stack,"",@progbits
