/* gemver.S -- x86-64, System V ABI, GNU as (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * Registers at entry:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   xmm0 = alpha, xmm1 = beta
 *   stack: [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
 */

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    /* after 5 pushes the incoming stack args are at rsp+48..rsp+72 */
    movq 48(%rsp), %rbx         /* rbx = w */
    movq 56(%rsp), %rbp         /* rbp = x */
    movq 64(%rsp), %r12         /* r12 = y */
    movq 72(%rsp), %r13         /* r13 = z */

    movq %rdi, %r14
    andq $-4, %r14              /* r14 = n rounded down to multiple of 4 */

/* ------------------------------------------------------------------
 * Phase 1: A = A + u1*v1^T + u2*v2^T
 * ------------------------------------------------------------------ */
    xorq %r10, %r10             /* i = 0 */
.Lp1_outer:
    movq %r10, %rax
    imulq %rdi, %rax            /* i*n */
    leaq (%rsi,%rax,8), %rax    /* rax = &A[i*n] */
    vbroadcastsd (%rdx,%r10,8), %ymm2   /* u1[i] in all lanes */
    vbroadcastsd (%r8,%r10,8), %ymm3    /* u2[i] in all lanes */
    xorq %r11, %r11             /* j = 0 */
.Lp1_vec:
    cmpq %r14, %r11
    jae .Lp1_rem
    vmovupd (%rcx,%r11,8), %ymm4        /* v1[j..j+3] */
    vmovupd (%r9,%r11,8), %ymm5         /* v2[j..j+3] */
    vmovupd (%rax,%r11,8), %ymm6        /* A[i][j..j+3] */
    vmulpd %ymm2, %ymm4, %ymm4          /* u1[i]*v1[j] */
    vmulpd %ymm3, %ymm5, %ymm5          /* u2[i]*v2[j] */
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%r11,8)
    addq $4, %r11
    jmp .Lp1_vec
.Lp1_rem:
    cmpq %rdi, %r11
    jae .Lp1_next
    vmovsd (%rcx,%r11,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4          /* u1[i]*v1[j] */
    vmovsd (%r9,%r11,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5          /* u2[i]*v2[j] */
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd (%rax,%r11,8), %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%rax,%r11,8)
    incq %r11
    jmp .Lp1_rem
.Lp1_next:
    incq %r10
    cmpq %rdi, %r10
    jb .Lp1_outer

/* ------------------------------------------------------------------
 * Phase 2: x = x + beta*A^T*y + z
 * Step 2a: x = x + z
 * ------------------------------------------------------------------ */
    xorq %r11, %r11
.Lp2a_vec:
    cmpq %r14, %r11
    jae .Lp2a_rem
    vmovupd (%rbp,%r11,8), %ymm4
    vmovupd (%r13,%r11,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%r11,8)
    addq $4, %r11
    jmp .Lp2a_vec
.Lp2a_rem:
    cmpq %rdi, %r11
    jae .Lp2_init
    vmovsd (%rbp,%r11,8), %xmm4
    vmovsd (%r13,%r11,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rbp,%r11,8)
    incq %r11
    jmp .Lp2a_rem

/* Step 2b: for each row j, x[i] += (beta*y[j]) * A[j][i] */
.Lp2_init:
    xorq %r10, %r10             /* j = 0 */
.Lp2_outer:
    movq %r10, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %rax    /* rax = &A[j*n] */
    vmovsd (%r12,%r10,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4          /* tmp = beta*y[j] */
    vbroadcastsd %xmm4, %ymm4           /* broadcast tmp */
    xorq %r11, %r11             /* i = 0 */
.Lp2_vec:
    cmpq %r14, %r11
    jae .Lp2_rem
    vmovupd (%rax,%r11,8), %ymm5        /* A[j][i..i+3] */
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rbp,%r11,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp,%r11,8)
    addq $4, %r11
    jmp .Lp2_vec
.Lp2_rem:
    cmpq %rdi, %r11
    jae .Lp2_next
    vmovsd (%rax,%r11,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rbp,%r11,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rbp,%r11,8)
    incq %r11
    jmp .Lp2_rem
.Lp2_next:
    incq %r10
    cmpq %rdi, %r10
    jb .Lp2_outer

/* ------------------------------------------------------------------
 * Phase 3: w = w + alpha*A*x   (w[i] += alpha * dot(A[i][:], x))
 * ------------------------------------------------------------------ */
    xorq %r10, %r10             /* i = 0 */
.Lp3_outer:
    movq %r10, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %rax    /* rax = &A[i*n] */
    vxorpd %ymm7, %ymm7, %ymm7  /* accumulator */
    xorq %r11, %r11             /* j = 0 */
.Lp3_vec:
    cmpq %r14, %r11
    jae .Lp3_reduce
    vmovupd (%rax,%r11,8), %ymm4
    vmovupd (%rbp,%r11,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm7, %ymm7
    addq $4, %r11
    jmp .Lp3_vec
.Lp3_reduce:
    vextractf128 $1, %ymm7, %xmm5
    vaddpd %xmm5, %xmm7, %xmm7          /* [s0+s2, s1+s3] */
    vunpckhpd %xmm7, %xmm7, %xmm6
    vaddsd %xmm6, %xmm7, %xmm7          /* total in low lane of xmm7 */
.Lp3_rem:
    cmpq %rdi, %r11
    jae .Lp3_store
    vmovsd (%rax,%r11,8), %xmm4
    vmovsd (%rbp,%r11,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm7, %xmm7
    incq %r11
    jmp .Lp3_rem
.Lp3_store:
    vmulsd %xmm0, %xmm7, %xmm7          /* alpha * dot */
    vmovsd (%rbx,%r10,8), %xmm4
    vaddsd %xmm7, %xmm4, %xmm4
    vmovsd %xmm4, (%rbx,%r10,8)         /* w[i] += alpha*dot */
    incq %r10
    cmpq %rdi, %r10
    jb .Lp3_outer

    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
