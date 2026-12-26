/* x86-64 GEMM implementation (System V ABI, AT&T syntax) */
.text
.globl gemm

gemm:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* C */

    /* Stack after 6 pushes: A at 56(%rsp), B at 64(%rsp) */
    movq    56(%rsp), %rbx      /* A */
    movq    64(%rsp), %rbp      /* B */

    /* Save alpha and beta in xmm8, xmm9 (caller-saved, no calls) */
    vmovapd %xmm0, %xmm8        /* alpha */
    vmovapd %xmm1, %xmm9        /* beta */

    /* Outer loop over i */
    xorl    %r8d, %r8d          /* i = 0 */
.Li_loop:
    cmpq    %r8, %r12
    jle     .Lend               /* if i >= ni, exit */

    /* Compute row pointers */
    movq    %r8, %rax
    imulq   %r13, %rax          /* i*nj */
    leaq    (%r15,%rax,8), %rdi /* C_row */
    movq    %r8, %rax
    imulq   %r14, %rax          /* i*nk */
    leaq    (%rbx,%rax,8), %rsi /* A_row */

    /* Inner loop over j in blocks of 4 (vectorized) */
    xorl    %r10d, %r10d        /* j = 0 */
.Lj_loop:
    /* Check if j+4 > nj -> remainder */
    movq    %r10, %rax
    addq    $4, %rax
    cmpq    %r13, %rax
    jg      .Lj_remainder

    /* Vector case: process j..j+3 */
    vxorpd  %ymm12, %ymm12, %ymm12   /* acc = 0 */

    /* Inner loop over k */
    xorl    %r11d, %r11d        /* k = 0 */
.Lk_loop:
    cmpq    %r11, %r14
    je      .Lk_done

    /* a = A_row[k]; a = alpha * a */
    vmovsd  (%rsi,%r11,8), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm13      /* broadcast to 4 lanes */

    /* Load B[k][j..j+3] */
    movq    %rbp, %rax
    movq    %r11, %rcx
    imulq   %r13, %rcx          /* k*nj */
    addq    %r10, %rcx          /* + j */
    shlq    $3, %rcx
    addq    %rcx, %rax
    vmovupd (%rax), %ymm14

    /* acc += alpha * a * B */
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm12, %ymm12

    incq    %r11
    jmp     .Lk_loop

.Lk_done:
    /* C = beta * C + acc */
    movq    %rdi, %rax
    movq    %r10, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    vmovupd (%rax), %ymm14      /* load C[j..j+3] */
    vbroadcastsd %xmm9, %ymm13  /* beta in ymm13 */
    vmulpd  %ymm13, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm12, %ymm12
    vmovupd %ymm12, (%rax)

    addq    $4, %r10
    jmp     .Lj_loop

    /* Scalar remainder for j */
.Lj_remainder:
    cmpq    %r10, %r13
    jle     .Lnext_i            /* if j >= nj, go to next i */

.Lj_remainder_loop:
    cmpq    %r10, %r13
    jle     .Lnext_i

    vxorpd  %xmm12, %xmm12, %xmm12  /* sum = 0 */
    xorl    %r11d, %r11d        /* k = 0 */
.Lrem_k_loop:
    cmpq    %r11, %r14
    je      .Lrem_k_done

    vmovsd  (%rsi,%r11,8), %xmm10   /* a = A_row[k] */
    vmulsd  %xmm8, %xmm10, %xmm10   /* alpha * a */

    /* B[k][j] */
    movq    %rbp, %rax
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %r10, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    vmovsd  (%rax), %xmm14
    vmulsd  %xmm10, %xmm14, %xmm14  /* alpha * a * B */
    vaddsd  %xmm14, %xmm12, %xmm12  /* sum += ... */

    incq    %r11
    jmp     .Lrem_k_loop

.Lrem_k_done:
    /* C[i][j] = beta * C[i][j] + sum */
    movq    %rdi, %rax
    movq    %r10, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    vmovsd  (%rax), %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vmovsd  %xmm12, (%rax)

    incq    %r10
    jmp     .Lj_remainder_loop

.Lnext_i:
    incq    %r8
    jmp     .Li_loop

.Lend:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
