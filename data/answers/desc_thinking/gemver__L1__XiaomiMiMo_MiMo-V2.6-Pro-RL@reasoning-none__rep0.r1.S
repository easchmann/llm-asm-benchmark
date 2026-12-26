/*
 * gemver - PolyBench kernel
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    += beta * sum_j A[j][i]*y[j] + z[i]
 *   w[i]    += alpha * sum_j A[i][j]*x[j]
 */

.globl gemver
gemver:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Stack layout after 6 pushes:
       +48(%rsp) = w  (+56 with alignment)
       +56(%rsp) = x  (+64)
       +64(%rsp) = y  (+72)
       +72(%rsp) = z  (+80)
    */
    /* Communicate parameters */
    movq %rdi, %r13          /* r13 = n */
    movq %rsi, %r12          /* r12 = A */
    movq %rdx, %rbx          /* rbx = u1 */
    movq %rcx, %r15          /* r15 = v1 */
    movq %r8,  %rbp          /* rbp = u2 */
    movq %r9,  %r11          /* r11 = v2 */

    /* Load stack arguments */
    movq 48(%rsp), %rax      /* rax = w */
    movq %rax, %r14
    movq 56(%rsp), %rax      /* rax = x */
    movq %rax, %r10
    movq 64(%rsp), %rax      /* rax = y */
    movq %rax, %rsi
    movq 72(%rsp), %rax      /* rax = z */
    movq %rax, %rdx

    /* Let's assume 8 pushes if we align, but let's just use +48 */
    /* Correction: if we push 6, stack args start at 48(%rsp). */
    /* We pushed 6 registers. */
    /* We will verify offsets. */
    /* Actually, we must push to make total 8 pushes to align? Not required by ABI but good. */
    /* Let's just do it simply. */
    
    /* Re-read stack args correctly */
    /* We pushed 6 registers. */
    /* Wait, the offsets are 48(%rsp), 56(%rsp), 64(%rsp), 72(%rsp). */
    
    /* We'll use these:
       %r14 = w
       %r10 = x
       %rsi = y
       %rdx = z
       %xmm0 = alpha
       %xmm1 = beta
    */

    /* Save alpha and beta */
    /* We need to save alpha (xmm0) and beta (xmm1) to registers that won't be clobbered */
    /* Let's push them to stack to be safe. */
    subq $16, %rsp           /* Make space for alpha and beta */
    movsd %xmm0, (%rsp)      /* Save alpha */
    movsd %xmm1, 8(%rsp)     /* Save beta */

    /* Now stack arguments are at 48(%rsp) + 16 = 64(%rsp) etc. */
    /* Actually, we must re-read them. */
    movq 64(%rsp), %r14      /* w */
    movq 72(%rsp), %r10      /* x */
    movq 80(%rsp), %rsi      /* y */
    movq 88(%rsp), %rdx      /* z */

    /* ------------------------------------------------------------ */
    /* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                */
    /* ------------------------------------------------------------ */
    testq %r13, %r13
    jle .Lphase1_done

    leaq (%r13, %r13, 2), %rax   /* rax = 3*n */
    leaq (%r13, %rax, 2), %rax   /* rax = 7*n */
    leaq (%r13, %rax, 4), %rax   /* rax = 15*n */
    movq %rax, %r8           /* r8 = 15*n */

    xorq %rcx, %rcx          /* i = 0 */

.Lphase1_row:
    vmovsd (%rbx, %rcx, 8), %xmm12   /* u1[i] */
    vmovsd (%rbp, %rcx, 8), %xmm13   /* u2[i] */
    vbroadcastsd %xmm12, %ymm12
    vbroadcastsd %xmm13, %ymm13

    /* Row pointer */
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r12, %rax, 8), %rdi      /* rdi = &A[i][0] */

    xorq %rdx, %rdx          /* j = 0 */
    movq %r13, %r9
    andq $-4, %r9            /* j_lim = n & ~3 */

    testq %r9, %r9
    jle .Lphase1_tail

.Lphase1_vec:
    vmovupd (%r15, %rdx, 8), %ymm0
    vmovupd (%r11, %rdx, 8), %ymm1
    vmulpd %ymm12, %ymm0, %ymm0
    vmulpd %ymm13, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd (%rdi, %rdx, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rdx, 8)
    addq $4, %rdx
    cmpq %rdx, %r9
    ja .Lphase1_vec

.Lphase1_tail:
    cmpq %rdx, %r13
    jle .Lphase1_next

.Lphase1_tail_loop:
    vmovsd (%r15, %rdx, 8), %xmm0
    vmovsd (%r11, %rdx, 8), %xmm1
    vmulsd %xmm12, %xmm0, %xmm0
    vmulsd %xmm13, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vaddsd (%rdi, %rdx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %rdx, 8)
    addq $1, %rdx
    cmpq %rdx, %r13
    jg .Lphase1_tail_loop

.Lphase1_next:
    addq $1, %rcx
    cmpq %rcx, %r13
    jg .Lphase1_row

.Lphase1_done:
    /* ------------------------------------------------------------ */
    /* Phase 2+3: x[i] += beta * sum_j A[j][i]*y[j] + z[i]          */
    /* ------------------------------------------------------------ */
    movsd 8(%rsp), %xmm0     /* beta */
    vbroadcastsd %xmm0, %ymm13   /* ymm13 = [beta] */

    testq %r13, %r13
    jle .Lphase4

    xorq %rcx, %rcx          /* i = 0 */

.Lphase2_col:
    vpxor %ymm0, %ymm0, %ymm0     /* acc = 0 */
    vpxor %ymm1, %ymm1, %ymm1     /* acc2 = 0 */

    xorq %rdx, %rdx          /* j = 0 */
    movq %r13, %r9
    andq $-8, %r9            /* j_lim = n & ~7 */
    testq %r9, %r9
    jle .Lphase2_tail

.Lphase2_vec:
    /* Load y[j..j+3] and y[j+4..j+7] */
    vmovupd (%rsi, %rdx, 8), %ymm2
    vmovupd 32(%rsi, %rdx, 8), %ymm3

    /* Load A[j..j+7][i] (strided) */
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r12, %rax, 8), %xmm4
    vmovsd 512(%r12, %rax, 8), %xmm5
    vunpcklpd %xmm5, %xmm4, %xmm4
    addq %r13, %rax
    vmovsd (%r12, %rax, 8), %xmm5
    vmovsd 512(%r12, %rax, 8), %xmm6
    vunpcklpd %xmm6, %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4

    addq %r13, %rax
    vmovsd (%r12, %rax, 8), %xmm7
    vmovsd 512(%r12, %rax, 8), %xmm8
    vunpcklpd %xmm8, %xmm7, %xmm7
    addq %r13, %rax
    vmovsd (%r12, %rax, 8), %xmm8
    vmovsd 512(%r12, %rax, 8), %xmm9
    vunpcklpd %xmm9, %xmm8, %xmm8
    vinsertf128 $1, %xmm8, %ymm7, %ymm7

    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm7, %ymm1, %ymm1

    addq $8, %rdx
    cmpq %rdx, %r9
    ja .Lphase2_vec

.Lphase2_tail:
    cmpq %rdx, %r13
    jle .Lphase2_reduce

.Lphase2_scalar:
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r12, %rax, 8), %xmm2
    vmovsd (%rsi, %rdx, 8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $1, %rdx
    cmpq %rdx, %r13
    jg .Lphase2_scalar

.Lphase2_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmulsd %xmm13, %xmm0, %xmm0
    vaddsd (%r10, %rcx, 8), %xmm0, %xmm0
    vaddsd (%rdx, %rcx, 8), %xmm0, %xmm0   /* + z[i] */
    vmovsd %xmm0, (%r10, %rcx, 8)

    addq $1, %rcx
    cmpq %rcx, %r13
    jg .Lphase2_col

.Lphase4:
    /* ------------------------------------------------------------ */
    /* Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]                   */
    /* ------------------------------------------------------------ */
    movsd (%rsp), %xmm0      /* alpha */
    vbroadcastsd %xmm0, %ymm12   /* ymm12 = [alpha] */

    testq %r13, %r13
    jle .Lexit

    xorq %rcx, %rcx          /* i = 0 */

.Lphase4_row:
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1

    /* Row pointer */
    movq %rcx, %rdi
    imulq %r13, %rdi
    leaq (%r12, %rdi, 8), %rdi  /* rdi = &A[i][0] */

    xorq %rdx, %rdx
    movq %r13, %r9
    andq $-8, %r9
    testq %r9, %r9
    jle .Lphase4_tail

.Lphase4_vec:
    vmovupd (%rdi, %rdx, 8), %ymm2
    vmovupd (%r10, %rdx, 8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rdi, %rdx, 8), %ymm2
    vmovupd 32(%r10, %rdx, 8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $8, %rdx
    cmpq %rdx, %r9
    ja .Lphase4_vec

.Lphase4_tail:
    cmpq %rdx, %r13
    jle .Lphase4_reduce

.Lphase4_scalar:
    vmovsd (%rdi, %rdx, 8), %xmm2
    vmovsd (%r10, %rdx, 8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $1, %rdx
    cmpq %rdx, %r13
    jg .Lphase4_scalar

.Lphase4_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmulsd %xmm12, %xmm0, %xmm0
    vaddsd (%r14, %rcx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r14, %rcx, 8)

    addq $1, %rcx
    cmpq %rcx, %r13
    jg .Lphase4_row

.Lexit:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
