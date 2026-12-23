/* heat3d.S - 3D heat equation solver */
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

    /* Compute constants */
    leaq    -2(%r12), %r14      /* r14 = n-2 (loop bound) */
    
    /* row_stride = n * 8 */
    movq    %r12, %rbp
    shlq    $3, %rbp            /* rbp = n*8 */
    
    /* plane_stride = n * row_stride = n*n*8 */
    movq    %r12, %rax
    imulq   %rbp, %rax
    movq    %rax, %r15          /* r15 = plane_stride */

    /* Set up vector constants */
    movsd   .Lc125(%rip), %xmm6   /* 0.125 */
    movsd   .Lc2(%rip), %xmm7      /* 2.0 */
    vbroadcastsd %xmm6, %ymm8      /* ymm8 = {0.125,0.125,0.125,0.125} */
    vbroadcastsd %xmm7, %ymm9      /* ymm9 = {2.0,2.0,2.0,2.0} */

.Ltloop:
    cmpq    $0, %r13
    jle     .Ldone

    /* ====== Pass 1: compute B from A ====== */
    movq    $1, %r10            /* i = 1 */
    
.Liloop1:
    cmpq    %r14, %r10
    jg      .Lpass2

    /* Compute A_i_ptr = A + i*plane_stride */
    movq    %r10, %rax
    imulq   %r15, %rax
    movq    %r8, %r11
    addq    %rax, %r11          /* r11 = A_i */
    
    movq    %r11, %rsi
    subq    %r15, %rsi          /* rsi = A_{i-1} */
    movq    %r11, %rdi
    addq    %r15, %rdi          /* rdi = A_{i+1} */
    
    movq    %r9, %rdx
    addq    %rax, %rdx          /* rdx = B_i */

    movq    $1, %rbx            /* j = 1 */

.Ljloop1:
    cmpq    %r14, %rbx
    jg      .Lnext_i1

    /* Compute row offset = j * row_stride */
    movq    %rbx, %rcx
    imulq   %rbp, %rcx

    /* Pointers for this row */
    movq    %rsi, %rax
    addq    %rcx, %rax          /* rax = A_{i-1}[j] */
    movq    %r11, %r12
    addq    %rcx, %r12          /* r12 = A_i[j] */
    movq    %rdi, %r13
    addq    %rcx, %r13          /* r13 = A_{i+1}[j] */
    movq    %rdx, %r14
    addq    %rcx, %r14          /* r14 = B_i[j] */

    /* k loop: vector part */
    movq    $1, %rbp            /* k = 1 */
    movq    %r12, %r15          /* save A_i[j] in r15 */
    
    /* Compute max vector k: n-2-3 */
    movq    %rdi, %r10          /* save A_{i+1} base */
    movq    %rsi, %r11          /* save A_{i-1} base */
    movq    %rdx, %r12          /* save B_i base */
    movq    %rcx, %r13          /* save row offset */
    movq    %rbx, %r14          /* save j */
    
    movq    %r12, %rax          /* get n */
    movq    %r12, %rcx
    subq    $5, %rcx            /* max k for vector = n-4? No, n-2-3 = n-5 */
    /* Actually: k+3 <= n-2, so k <= n-5 */
    movq    %r12, %rcx
    subq    $5, %rcx            /* max k = n-5 */
    cmpq    %rbp, %rcx
    jl      .Lscalar1

.Lvector1:
    /* Load A_i[k..k+3] */
    vmovupd (%r15,%rbp,8), %ymm0   /* ymm0 = A_i[k..k+3] */

    /* A_{i+1}[k] - A_i[k] */
    vmovupd (%r13,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* A_{i-1}[k] - A_i[k] */
    vmovupd (%rax,%rbp,8), %ymm2    /* rax = A_{i-1}[j] */
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1: A_i[j+1][k] */
    leaq    1(%r14), %rax
    imulq   %rbp, %rax          /* (j+1)*row_stride */
    movq    %r12, %rcx
    addq    %r15, %rcx          /* A_i base */
    addq    %rax, %rcx          /* A_i[j+1] */
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1: A_i[j-1][k] */
    leaq    -1(%r14), %rax
    imulq   %rbp, %rax
    movq    %r12, %rcx
    addq    %r15, %rcx
    addq    %rax, %rcx          /* A_i[j-1] */
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1: A_i[j][k+1] */
    leaq    1(%rbp), %rax
    movq    %r15, %rcx
    addq    %rax, %rcx
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1: A_i[j][k-1] */
    leaq    -1(%rbp), %rax
    movq    %r15, %rcx
    addq    %rax, %rcx
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* add original A_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* store to B */
    vmovupd %ymm1, (%r14,%rbp,8)   /* r14 = B_i[j] */

    /* advance k by 4 */
    addq    $4, %rbp
    
    /* check loop condition: k <= n-5 */
    movq    %r12, %rcx
    subq    $5, %rcx
    cmpq    %rbp, %rcx
    jge     .Lvector1

.Lscalar1:
    /* scalar remainder */
    cmpq    %r14, %rbp
    jg      .Lnext_j1
    
    /* recompute n for bounds check */
    movq    %r12, %rcx
    subq    $2, %rcx            /* n-1? No, n-2 = max k */

.Lscalarloop1:
    /* Load A_i[j][k] */
    movq    (%r15,%rbp,8), %xmm0   /* xmm0 = A_i[j][k] */
    
    /* A_{i+1}[j][k] - A_i[j][k] */
    movq    (%r13,%rbp,8), %xmm1   /* A_{i+1}[j][k] */
    subsd   %xmm0, %xmm1
    mulsd   %xmm6, %xmm1
    
    /* A_{i-1}[j][k] - A_i[j][k] */
    movq    (%rax,%rbp,8), %xmm2   /* A_{i-1}[j][k] */
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* j+1 */
    leaq    1(%r14), %rcx
    imulq   %rbp, %rcx
    movq    %r12, %r10          /* use r10 as scratch */
    addq    %r15, %r10          /* A_i base */
    addq    %rcx, %r10          /* A_i[j+1] */
    movq    (%r10,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* j-1 */
    leaq    -1(%r14), %rcx
    imulq   %rbp, %rcx
    movq    %r12, %r10
    addq    %r15, %r10
    addq    %rcx, %r10          /* A_i[j-1] */
    movq    (%r10,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* k+1 */
    movq    8(%r15,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* k-1 */
    movq    -8(%r15,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* add original */
    addsd   %xmm0, %xmm1

    /* store to B */
    movq    %r14, %r10
    movq    %r12, %r11          /* n */
    leaq    -2(%r11), %r11      /* n-2 */
    cmpq    %r11, %r10          /* check j bound? No, we're in scalar */
    /* Actually just store */
    movq    %r14, %r10
    addq    %r15, %r10          /* B_i[j] */
    movq    %xmm1, (%r10,%rbp,8)

    /* increment k */
    incq    %rbp
    movq    %r12, %rcx
    subq    $2, %rcx
    cmpq    %rbp, %rcx
    jge     .Lscalarloop1

.Lnext_j1:
    /* restore registers for next j */
    movq    %r12, %r10          /* n */
    movq    %r15, %rbp          /* row_stride */
    incq    %rbx                /* j++ */
    jmp     .Ljloop1

.Lnext_i1:
    incq    %r10                /* i++ */
    jmp     .Liloop1

.Lpass2:
    /* ====== Pass 2: compute A from B ====== */
    movq    $1, %r10            /* i = 1 */
    
.Liloop2:
    cmpq    %r14, %r10
    jg      .Ldec_t

    /* Compute B_i_ptr = B + i*plane_stride */
    movq    %r10, %rax
    imulq   %r15, %rax
    movq    %r9, %r11
    addq    %rax, %r11          /* r11 = B_i */
    
    movq    %r11, %rsi
    subq    %r15, %rsi          /* rsi = B_{i-1} */
    movq    %r11, %rdi
    addq    %r15, %rdi          /* rdi = B_{i+1} */
    
    movq    %r8, %rdx
    addq    %rax, %rdx          /* rdx = A_i */

    movq    $1, %rbx            /* j = 1 */

.Ljloop2:
    cmpq    %r14, %rbx
    jg      .Lnext_i2

    /* Compute row offset = j * row_stride */
    movq    %rbx, %rcx
    imulq   %rbp, %rcx

    /* Pointers for this row */
    movq    %rsi, %rax
    addq    %rcx, %rax          /* rax = B_{i-1}[j] */
    movq    %r11, %r12
    addq    %rcx, %r12          /* r12 = B_i[j] */
    movq    %rdi, %r13
    addq    %rcx, %r13          /* r13 = B_{i+1}[j] */
    movq    %rdx, %r14
    addq    %rcx, %r14          /* r14 = A_i[j] */

    /* k loop: vector part */
    movq    $1, %rbp            /* k = 1 */
    movq    %r12, %r15          /* save B_i[j] in r15 */
    
    /* Save registers we need to preserve across j loop */
    movq    %rdi, %r10          /* save B_{i+1} base */
    movq    %rsi, %r11          /* save B_{i-1} base */
    movq    %rdx, %r12          /* save A_i base */
    movq    %rcx, %r13          /* save row offset */
    movq    %rbx, %r14          /* save j */
    
    movq    %r12, %rax          /* get n */
    movq    %r12, %rcx
    subq    $5, %rcx            /* max k = n-5 */
    cmpq    %rbp, %rcx
    jl      .Lscalar2

.Lvector2:
    /* Load B_i[k..k+3] */
    vmovupd (%r15,%rbp,8), %ymm0   /* ymm0 = B_i[k..k+3] */

    /* B_{i+1}[k] - B_i[k] */
    vmovupd (%r13,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* B_{i-1}[k] - B_i[k] */
    vmovupd (%rax,%rbp,8), %ymm2    /* rax = B_{i-1}[j] */
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1: B_i[j+1][k] */
    leaq    1(%r14), %rax
    imulq   %rbp, %rax
    movq    %r12, %rcx
    addq    %r15, %rcx          /* B_i base */
    addq    %rax, %rcx          /* B_i[j+1] */
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1: B_i[j-1][k] */
    leaq    -1(%r14), %rax
    imulq   %rbp, %rax
    movq    %r12, %rcx
    addq    %r15, %rcx
    addq    %rax, %rcx          /* B_i[j-1] */
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1: B_i[j][k+1] */
    leaq    1(%rbp), %rax
    movq    %r15, %rcx
    addq    %rax, %rcx
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1: B_i[j][k-1] */
    leaq    -1(%rbp), %rax
    movq    %r15, %rcx
    addq    %rax, %rcx
    vmovupd (%rcx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* add original B_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* store to A */
    vmovupd %ymm1, (%r14,%rbp,8)   /* r14 = A_i[j] */

    /* advance k by 4 */
    addq    $4, %rbp
    
    /* check loop condition: k <= n-5 */
    movq    %r12, %rcx
    subq    $5, %rcx
    cmpq    %rbp, %rcx
    jge     .Lvector2

.Lscalar2:
    /* scalar remainder */
    cmpq    %r14, %rbp
    jg      .Lnext_j2
    
    movq    %r12, %rcx
    subq    $2, %rcx            /* n-2 = max k */

.Lscalarloop2:
    /* Load B_i[j][k] */
    movq    (%r15,%rbp,8), %xmm0   /* xmm0 = B_i[j][k] */
    
    /* B_{i+1}[j][k] - B_i[j][k] */
    movq    (%r13,%rbp,8), %xmm1   /* B_{i+1}[j][k] */
    subsd   %xmm0, %xmm1
    mulsd   %xmm6, %xmm1
    
    /* B_{i-1}[j][k] - B_i[j][k] */
    movq    (%rax,%rbp,8), %xmm2   /* B_{i-1}[j][k] */
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* j+1 */
    leaq    1(%r14), %rcx
    imulq   %rbp, %rcx
    movq    %r12, %r10          /* use r10 as scratch */
    addq    %r15, %r10          /* B_i base */
    addq    %rcx, %r10          /* B_i[j+1] */
    movq    (%r10,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* j-1 */
    leaq    -1(%r14), %rcx
    imulq   %rbp, %rcx
    movq    %r12, %r10
    addq    %r15, %r10
    addq    %rcx, %r10          /* B_i[j-1] */
    movq    (%r10,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* k+1 */
    movq    8(%r15,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* k-1 */
    movq    -8(%r15,%rbp,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    /* add original */
    addsd   %xmm0, %xmm1

    /* store to A */
    movq    %r14, %r10
    addq    %r15, %r10          /* A_i[j] */
    movq    %xmm1, (%r10,%rbp,8)

    /* increment k */
    incq    %rbp
    movq    %r12, %rcx
    subq    $2, %rcx
    cmpq    %rbp, %rcx
    jge     .Lscalarloop2

.Lnext_j2:
    /* restore registers for next j */
    movq    %r12, %r10          /* n */
    movq    %r15, %rbp          /* row_stride */
    incq    %rbx                /* j++ */
    jmp     .Ljloop2

.Lnext_i2:
    incq    %r10                /* i++ */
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
