.section .text
.globl cholesky
.type cholesky, @function

cholesky:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = n, rsi = A */
    movq    %rdi, %r13        /* r13 = n */
    movq    %rsi, %r14        /* r14 = A (base address) */
    xorl    %ebx, %ebx        /* rbx = j = 0 */
    xorpd   %xmm5, %xmm5      /* xmm5 = 0.0 */

.Louter_loop:
    cmpq    %rbx, %r13
    jge     .Ldone            /* if j >= n, exit */

    /* Compute row_j = A + j * n * 8 */
    movq    %rbx, %rax
    imulq   %r13, %rax        /* rax = j * n */
    shlq    $3, %rax          /* rax = j * n * 8 */
    movq    %r14, %r15
    addq    %rax, %r15        /* r15 = row_j */

    /* Load d = A[j][j] */
    movsd   (%r15,%rbx,8), %xmm4

    /* Compute sum of squares of row_j[0..j-1] */
    vxorpd  %ymm1, %ymm1, %ymm1   /* ymm1 = 0 (vector accumulator) */
    movq    %rbx, %r8
    andq    $-4, %r8              /* r8 = vector_limit = j & ~3 */
    xorq    %rcx, %rcx            /* rcx = k = 0 */
    testq   %r8, %r8
    jz      .Lscalar_d_start

.Lvector_d_loop:
    vmovupd (%r15,%rcx,8), %ymm0      /* load 4 doubles from row_j[k] */
    vmulpd  %ymm0, %ymm0, %ymm0       /* square */
    vaddpd  %ymm0, %ymm1, %ymm1       /* accumulate */
    addq    $4, %rcx
    cmpq    %rcx, %r8
    jg      .Lvector_d_loop

.Lscalar_d_start:
    /* Horizontal sum of ymm1 into xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* Now xmm1[0] holds sum of vector part */

    /* Scalar remainder loop */
    cmpq    %rcx, %rbx
    jle     .Ld_sum_done
.Lscalar_d_loop:
    movsd   (%r15,%rcx,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    addq    $1, %rcx
    cmpq    %rcx, %rbx
    jg      .Lscalar_d_loop

.Ld_sum_done:
    subsd   %xmm1, %xmm4          /* d = d - sum */

    /* Check if d > 0 */
    ucomisd %xmm5, %xmm4          /* compare d with 0 */
    jbe     .Lnot_positive        /* if d <= 0 or NaN, return j+1 */

    /* d = sqrt(d) */
    sqrtsd  %xmm4, %xmm4
    /* Store d back to A[j][j] */
    movsd   %xmm4, (%r15,%rbx,8)

    /* Loop over i = j+1 .. n-1 */
    movq    %rbx, %r12
    incq    %r12                  /* r12 = i = j+1 */
    cmpq    %r12, %r13
    jle     .Lnext_j              /* if j+1 >= n, skip inner loop */

.Li_loop:
    /* Compute row_i = A + i * n * 8 */
    movq    %r12, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    movq    %r14, %rdi
    addq    %rax, %rdi            /* rdi = row_i */

    /* Load s = A[i][j] */
    movsd   (%rdi,%rbx,8), %xmm6

    /* Compute sum_{k=0}^{j-1} A[i][k] * A[j][k] */
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rbx, %r8
    andq    $-4, %r8              /* r8 = vector_limit */
    xorq    %rcx, %rcx
    testq   %r8, %r8
    jz      .Lscalar_s_start

.Lvector_s_loop:
    vmovupd (%r15,%rcx,8), %ymm0      /* row_j[k] */
    vmovupd (%rdi,%rcx,8), %ymm2      /* row_i[k] */
    vmulpd  %ymm2, %ymm0, %ymm0       /* multiply */
    vaddpd  %ymm0, %ymm1, %ymm1       /* accumulate */
    addq    $4, %rcx
    cmpq    %rcx, %r8
    jg      .Lvector_s_loop

.Lscalar_s_start:
    /* Horizontal sum of ymm1 into xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Scalar remainder loop */
    cmpq    %rcx, %rbx
    jle     .Ls_sum_done
.Lscalar_s_loop:
    movsd   (%rdi,%rcx,8), %xmm0
    mulsd   (%r15,%rcx,8), %xmm0
    addsd   %xmm0, %xmm1
    addq    $1, %rcx
    cmpq    %rcx, %rbx
    jg      .Lscalar_s_loop

.Ls_sum_done:
    subsd   %xmm1, %xmm6          /* s = s - sum */
    divsd   %xmm4, %xmm6          /* s = s / d */
    /* Store s to A[i][j] */
    movsd   %xmm6, (%rdi,%rbx,8)

    incq    %r12
    cmpq    %r12, %r13
    jg      .Li_loop

.Lnext_j:
    incq    %rbx
    jmp     .Louter_loop

.Lnot_positive:
    movq    %rbx, %rax
    incq    %rax                  /* return j+1 */
    jmp     .Lreturn

.Ldone:
    xorl    %eax, %eax            /* return 0 */

.Lreturn:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size cholesky, .-cholesky
