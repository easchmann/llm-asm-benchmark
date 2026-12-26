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
    movq    %r8, %r11
    addq    %rcx, %r11          /* r11 = A + i*plane_stride = A_i */

    /* A_{i-1} = A_i - plane_stride */
    movq    %r11, %r12
    subq    %rbp, %r12          /* r12 = A_{i-1} */

    /* A_{i+1} = A_i + plane_stride */
    movq    %r11, %r13
    addq    %rbp, %r13          /* r13 = A_{i+1} */

    /* j loop */
    movq    $1, %rbx            /* j = 1 */

.Ljloop1:
    cmpq    %r10, %rbx
    jg      .Lnext_i1

    /* compute row offsets */
    movq    %rbx, %rcx
    imulq   %r15, %rcx          /* j * row_stride */

    /* Row pointers */
    movq    %r12, %rsi
    addq    %rcx, %rsi          /* rsi = A_{i-1}[j] */
    movq    %r11, %rdi
    addq    %rcx, %rdi          /* rdi = A_i[j] */
    movq    %r13, %rdx
    addq    %rcx, %rdx          /* rdx = A_{i+1}[j] */

    /* B row pointer */
    movq    %r9, %rsi
    addq    %rcx, %rsi          /* rsi = B[j] */

    /* k loop: vector part */
    movq    $1, %rbp            /* k = 1 */
    movq    %r14, %rax
    subq    $3, %rax            /* max k for vector */
    cmpq    %rbp, %rax
    jl      .Lscalar1

.Lvector1:
    /* Load A_i[k..k+3] */
    vmovupd (%rdi,%rbp,8), %ymm0   /* ymm0 = A_i[k..k+3] */

    /* A_{i+1}[k] - A_i[k] */
    vmovupd (%rdx,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* A_{i-1}[k] - A_i[k] */
    vmovupd (%rsi,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1 row: A_i[j+1][k] */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r15, %rax
    movq    %r11, %rsi
    addq    %rax, %rsi
    vmovupd (%rsi,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1 row: A_i[j-1][k] */
    movq    %rbx, %rax
    decq    %rax
    imulq   %r15, %rax
    movq    %r11, %rsi
    addq    %rax, %rsi
    vmovupd (%rsi,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1: A_i[k+1] */
    movq    %rbp, %rax
    incq    %rax
    leaq    (%rdi,%rax,8), %rsi
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1: A_i[k-1] */
    movq    %rbp, %rax
    decq    %rax
    leaq    (%rdi,%rax,8), %rsi
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* Add original A_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i][j][k] */
    movq    %r9, %rsi
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rax, %rsi
    vmovupd %ymm1, (%rsi,%rbp,8)

    /* Advance k */
    addq    $4, %rbp
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rbp, %rax
    jge     .Lvector1

.Lscalar1:
    /* scalar remainder for k */
    cmpq    %r14, %rbp
    jg      .Lnext_j1

.Lscalarloop1:
    /* Compute single element */
    movq    %rbp, %rax
    imulq   $8, %rax

    /* A_{i+1}[j][k] */
    movq    (%rdx,%rax), %xmm0
    /* A_i[j][k] */
    movq    (%rdi,%rax), %xmm1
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
    movq    %rdi, %rsi
    addq    %r11, %rsi
    movq    (%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j-1 */
    movq    %rbx, %r11
    decq    %r11
    imulq   %r15, %r11
    movq    %rdi, %rsi
    addq    %r11, %rsi
    movq    (%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k+1 */
    movq    8(%rdi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k-1 */
    movq    -8(%rdi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* add original A_i */
    addsd   %xmm1, %xmm0

    /* store to B */
    movq    %r9, %rsi
    movq    %rbx, %r11
    imulq   %r15, %r11
    addq    %r11, %rsi
    movq    %xmm0, (%rsi,%rax)

    /* increment k */
    incq    %rbp
    cmpq    %r14, %rbp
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
    movq    %r9, %r11
    addq    %rcx, %r11          /* r11 = B_i */

    /* B_{i-1} = B_i - plane_stride */
    movq    %r11, %r12
    subq    %rbp, %r12          /* r12 = B_{i-1} */

    /* B_{i+1} = B_i + plane_stride */
    movq    %r11, %r13
    addq    %rbp, %r13          /* r13 = B_{i+1} */

    /* j loop */
    movq    $1, %rbx

.Ljloop2:
    cmpq    %r14, %rbx
    jg      .Lnext_i2

    /* compute row offsets */
    movq    %rbx, %rcx
    imulq   %r15, %rcx

    /* Row pointers */
    movq    %r12, %rsi
    addq    %rcx, %rsi          /* rsi = B_{i-1}[j] */
    movq    %r11, %rdi
    addq    %rcx, %rdi          /* rdi = B_i[j] */
    movq    %r13, %rdx
    addq    %rcx, %rdx          /* rdx = B_{i+1}[j] */

    /* A row pointer */
    movq    %r8, %rsi
    addq    %rcx, %rsi          /* rsi = A[j] */

    /* k loop: vector */
    movq    $1, %rbp            /* k = 1 */
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rbp, %rax
    jl      .Lscalar2

.Lvector2:
    /* Load B_i[k..k+3] */
    vmovupd (%rdi,%rbp,8), %ymm0   /* ymm0 = B_i[k..k+3] */

    /* B_{i+1}[k] - B_i[k] */
    vmovupd (%rdx,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* B_{i-1}[k] - B_i[k] */
    vmovupd (%rsi,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1 */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r15, %rax
    movq    %r11, %rsi
    addq    %rax, %rsi
    vmovupd (%rsi,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1 */
    movq    %rbx, %rax
    decq    %rax
    imulq   %r15, %rax
    movq    %r11, %rsi
    addq    %rax, %rsi
    vmovupd (%rsi,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1 */
    movq    %rbp, %rax
    incq    %rax
    leaq    (%rdi,%rax,8), %rsi
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1 */
    movq    %rbp, %rax
    decq    %rax
    leaq    (%rdi,%rax,8), %rsi
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* add original B_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* store to A */
    movq    %r8, %rsi
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rax, %rsi
    vmovupd %ymm1, (%rsi,%rbp,8)

    /* advance k */
    addq    $4, %rbp
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rbp, %rax
    jge     .Lvector2

.Lscalar2:
    /* scalar remainder */
    cmpq    %r14, %rbp
    jg      .Lnext_j2

.Lscalarloop2:
    movq    %rbp, %rax
    imulq   $8, %rax

    /* B_{i+1}[j][k] */
    movq    (%rdx,%rax), %xmm0
    /* B_i[j][k] */
    movq    (%rdi,%rax), %xmm1
    /* B_{i-1}[j][k] */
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
    movq    %rdi, %rsi
    addq    %r11, %rsi
    movq    (%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j-1 */
    movq    %rbx, %r11
    decq    %r11
    imulq   %r15, %r11
    movq    %rdi, %rsi
    addq    %r11, %rsi
    movq    (%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k+1 */
    movq    8(%rdi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k-1 */
    movq    -8(%rdi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* add original B_i */
    addsd   %xmm1, %xmm0

    /* store to A */
    movq    %r8, %rsi
    movq    %rbx, %r11
    imulq   %r15, %r11
    addq    %r11, %rsi
    movq    %xmm0, (%rsi,%rax)

    /* increment k */
    incq    %rbp
    cmpq    %r14, %rbp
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
