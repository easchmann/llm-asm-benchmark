/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
 * FP args: xmm0=alpha, xmm1=beta
 * Stack args (at entry, above return address): B, C, D
 *
 * Step 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * Step 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 */

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes = 48 bytes, plus 8 bytes return address = 56 bytes before our
       sub. Stack currently 16-aligned at function entry (ret addr makes it
       misaligned by 8, then 6 pushes (48, multiple of 16) keeps misalignment
       the same: 8 mod 16). We allocate 40 bytes to store A, B, C, D, alpha,
       beta... but B/C/D are already pointers (8 bytes each), A is a pointer,
       alpha/beta are doubles. Let's just store what we need. */
    subq    $40, %rsp        /* now rsp is 16-aligned (8 + 48 + 40 = 96) */

    /* Save alpha, beta, and A (register args) to stack slots before they
       could be disturbed; also fetch B, C, D from caller stack. */
    vmovsd  %xmm0, 0(%rsp)    /* alpha */
    vmovsd  %xmm1, 8(%rsp)    /* beta */
    movq    %r9, 16(%rsp)     /* A pointer */

    /* original stack args are located above: return addr + our pushes + our sub
       offset = 40 (our sub) + 48 (pushes) + 8 (ret addr) = 96 */
    movq    96(%rsp), %rax    /* B */
    movq    104(%rsp), %rbx   /* C */
    movq    112(%rsp), %r9    /* D (free to reuse r9 now) */
    movq    %rax, 24(%rsp)    /* store B */
    movq    %rbx, 32(%rsp)    /* store C */
    /* keep D in r9 for later use; but we need many regs for loop, so store it too */
    /* we only have 40 bytes allocated (0,8,16,24,32) - need one more slot for D */
    /* expand: reuse by storing D into unused high bits? Instead increase alloc. */

    /* Save scalar sizes into callee-saved regs */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* nl */

    /* Now registers:
         r12 = ni, r13 = nj, r14 = nk, r15 = nl
         [rsp+0] = alpha, [rsp+8] = beta, [rsp+16] = A, [rsp+24] = B, [rsp+32] = C
       Need D stored somewhere too - let's put D in rbp (callee-saved, currently
       holding old rbp value which we've already pushed, so it's free to reuse
       as a work register now). */
    movq    %r9, %rbp        /* D pointer */

    movq    %r8, %rdi        /* tmp pointer -> rdi (free, scalar args no longer needed) */

    vbroadcastsd %xmm0, %ymm2  /* ymm2 = alpha broadcast; xmm0 still holds alpha too */

    /*
     * Step 1: tmp = alpha * (A * B)
     * A ptr in [rsp+16], B ptr in [rsp+24], tmp ptr in rdi
     * ni=r12, nk=r14, nj=r13
     */
    movq    16(%rsp), %rsi   /* A */
    movq    24(%rsp), %rdx   /* B */

    xorq    %r8, %r8          /* i = 0 */
step1_i_loop:
    cmpq    %r12, %r8
    jge     step1_done

    /* &tmp[i][0] in rcx */
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rdi, %rax, 8), %rcx

    /* zero tmp row */
    xorq    %r9, %r9          /* j = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3
step1_zero_loop:
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      step1_zero_tail
    vmovupd %ymm3, (%rcx, %r9, 8)
    addq    $4, %r9
    jmp     step1_zero_loop
step1_zero_tail:
    cmpq    %r13, %r9
    jge     step1_zero_end
    vmovsd  %xmm3, (%rcx, %r9, 8)
    incq    %r9
    jmp     step1_zero_tail
step1_zero_end:

    /* for k in [0, nk): a = A[i][k]; tmp[i][j] += a * B[k][j] */
    xorq    %r9, %r9          /* k = 0 */
step1_k_loop:
    cmpq    %r14, %r9
    jge     step1_k_done

    /* A[i][k] */
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    vmovsd  (%rsi, %rax, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* &B[k][0] */
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%rdx, %rax, 8), %r10     /* r10 = &B[k][0] */

    xorq    %rax, %rax               /* j = 0 */
step1_j_loop:
    movq    %r13, %r11
    subq    %rax, %r11
    cmpq    $4, %r11
    jl      step1_j_tail
    vmovupd (%r10, %rax, 8), %ymm5
    vmovupd (%rcx, %rax, 8), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     step1_j_loop
step1_j_tail:
    cmpq    %r13, %rax
    jge     step1_j_end
    vmovsd  (%r10, %rax, 8), %xmm5
    vmovsd  (%rcx, %rax, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd  %xmm6, (%rcx, %rax, 8)
    incq    %rax
    jmp     step1_j_tail
step1_j_end:

    incq    %r9
    jmp     step1_k_loop
step1_k_done:

    /* scale tmp[i][*] by alpha now */
    xorq    %r9, %r9
step1_scale_loop:
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      step1_scale_tail
    vmovupd (%rcx, %r9, 8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %r9, 8)
    addq    $4, %r9
    jmp     step1_scale_loop
step1_scale_tail:
    cmpq    %r13, %r9
    jge     step1_scale_end
    vmovsd  (%rcx, %r9, 8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx, %r9, 8)
    incq    %r9
    jmp     step1_scale_tail
step1_scale_end:

    incq    %r8
    jmp     step1_i_loop
step1_done:

    /*
     * Step 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
     * tmp ptr in rdi, C ptr in [rsp+32], D ptr in rbp
     * ni=r12, nj(=K dim here)=r13, nl=r15
     */
    movq    32(%rsp), %rdx    /* C */
    vmovsd  8(%rsp), %xmm1    /* reload beta */
    vbroadcastsd %xmm1, %ymm1

    xorq    %r8, %r8          /* i = 0 */
step2_i_loop:
    cmpq    %r12, %r8
    jge     step2_done

    /* &D[i][0] in rcx */
    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%rbp, %rax, 8), %rcx

    /* scale D[i][*] by beta */
    xorq    %r9, %r9
step2_beta_loop:
    movq    %r15, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      step2_beta_tail
    vmovupd (%rcx, %r9, 8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %r9, 8)
    addq    $4, %r9
    jmp     step2_beta_loop
step2_beta_tail:
    cmpq    %r15, %r9
    jge     step2_beta_end
    vmovsd  (%rcx, %r9, 8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx, %r9, 8)
    incq    %r9
    jmp     step2_beta_tail
step2_beta_end:

    /* accumulate sum_k tmp[i][k]*C[k][j] */
    xorq    %r9, %r9          /* k = 0, range nj (=r13) */
step2_k_loop:
    cmpq    %r13, %r9
    jge     step2_k_done

    /* tmp[i][k] */
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    vmovsd  (%rdi, %rax, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* &C[k][0] */
    movq    %r9, %rax
    imulq   %r15, %rax
    leaq    (%rdx, %rax, 8), %r10     /* r10 = &C[k][0] */

    xorq    %rax, %rax               /* j = 0 */
step2_j_loop:
    movq    %r15, %r11
    subq    %rax, %r11
    cmpq    $4, %r11
    jl      step2_j_tail
    vmovupd (%r10, %rax, 8), %ymm5
    vmovupd (%rcx, %rax, 8), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     step2_j_loop
step2_j_tail:
    cmpq    %r15, %rax
    jge     step2_j_end
    vmovsd  (%r10, %rax, 8), %xmm5
    vmovsd  (%rcx, %rax, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd  %xmm6, (%rcx, %rax, 8)
    incq    %rax
    jmp     step2_j_tail
step2_j_end:

    incq    %r9
    jmp     step2_k_loop
step2_k_done:

    incq    %r8
    jmp     step2_i_loop
step2_done:

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
