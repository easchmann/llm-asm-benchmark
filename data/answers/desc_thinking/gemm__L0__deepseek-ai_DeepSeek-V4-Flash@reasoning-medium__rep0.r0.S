/* gemm implementation in x86-64 AT&T style, AVX2 vectorization */
    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* Preserve callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* C */
    movq    %r8,  %rbx          /* A */
    movq    %r9,  %rbp          /* B */

    /* Keep alpha, beta in xmm14, xmm15 */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    /* Broadcast alpha, beta to ymm14, ymm13 for later vector use */
    vbroadcastsd %xmm14, %ymm14
    vbroadcastsd %xmm15, %ymm13

    /* Loop over i */
    xorl    %edi, %edi          /* i = 0 */
.Louter_i:
    cmpq    %r12, %rdi
    jae     .Ldone

    /* Compute C_row = C + i*nj */
    movq    %rdi, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %r8    /* r8 = &C[i][0] */

    /* Scale C_row by beta */
    xorl    %esi, %esi          /* j = 0 */
.Lscale_j:
    cmpq    %r13, %rsi
    jae     .Lscale_done

    /* Check if at least 4 elements remain */
    movq    %r13, %rdx
    subq    %rsi, %rdx
    cmpq    $4, %rdx
    jl      .Lscale_scalar

    /* Vectorised scaling of 4 doubles */
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r8,%rcx), %r9
    vmovupd (%r9), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $4, %rsi
    jmp     .Lscale_j

.Lscale_scalar:
    /* Handle leftover (<4) elements */
    movq    %rsi, %rax
.Lscale_scalar_loop:
    cmpq    %r13, %rax
    jae     .Lscale_done
    leaq    (%r8,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx)
    incq    %rax
    jmp     .Lscale_scalar_loop

.Lscale_done:

    /* Loop over k */
    xorl    %ecx, %ecx          /* k = 0 */
.Lk_loop:
    cmpq    %r14, %rcx
    jae     .Lk_done

    /* Compute a = alpha * A[i*nk + k] */
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %r9
    movsd   (%r9), %xmm0
    mulsd   %xmm14, %xmm0       /* a in xmm0 */
    vmovapd %xmm0, %xmm2        /* keep scalar a for tail */
    vbroadcastsd %xmm0, %ymm12  /* broadcast a for vector ops */

    /* Loop over j */
    xorl    %esi, %esi          /* j = 0 */
.Lj_loop:
    cmpq    %r13, %rsi
    jae     .Lj_done

    /* Check if at least 4 elements remain */
    movq    %r13, %rdx
    subq    %rsi, %rdx
    cmpq    $4, %rdx
    jl      .Lj_scalar

    /* Vectorised update: C[i][j:j+3] += a * B[k][j:j+3] */
    /* Address of B[k][j] */
    movq    %rcx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %rbp, %rax
    leaq    (%rax,%rsi,8), %r11
    /* Address of C[i][j] */
    leaq    (%r8,%rsi,8), %r9

    vmovupd (%r11), %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vmovupd (%r9), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq    $4, %rsi
    jmp     .Lj_loop

.Lj_scalar:
    /* Scalar tail for j */
    movq    %rsi, %rax
.Lj_scalar_loop:
    cmpq    %r13, %rax
    jae     .Lj_done

    /* B[k][j] */
    movq    %rcx, %r10
    imulq   %r13, %r10
    addq    %rax, %r10
    shlq    $3, %r10
    leaq    (%rbp,%r10), %r11
    movsd   (%r11), %xmm0
    mulsd   %xmm2, %xmm0

    /* C[i][j] */
    leaq    (%r8,%rax,8), %rdx
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    incq    %rax
    jmp     .Lj_scalar_loop

.Lj_done:
    incq    %rcx                /* k++ */
    jmp     .Lk_loop

.Lk_done:
    incq    %rdi                /* i++ */
    jmp     .Louter_i

.Ldone:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
