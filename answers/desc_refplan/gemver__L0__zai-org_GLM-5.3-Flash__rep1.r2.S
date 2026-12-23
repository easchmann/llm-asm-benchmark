/* void gemver(long n, double alpha, double beta, double *A,
               const double *u1, const double *v1, const double *u2,
               const double *v2, double *w, double *x,
               const double *y, const double *z) */

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* after 6 pushes: ret addr at 48(%rsp); stack args:
       w = 56(%rsp), x = 64(%rsp), y = 72(%rsp), z = 80(%rsp) */

    movq %rdi, %rbp              /* rbp = n */
    movq 56(%rsp), %r10          /* r10 = w */
    movq 64(%rsp), %r11          /* r11 = x */
    movq 72(%rsp), %rbx          /* rbx = y */
    movq 80(%rsp), %r12          /* r12 = z */
    /* rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 */
    /* alpha stays in xmm0, beta stays in xmm1 */
    movq %rbp, %r15
    andq $-4, %r15               /* r15 = n & -4 (vector boundary) */

/* ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] -------- */
    xorl %r14d, %r14d            /* i = 0 */
    movq %rsi, %r13              /* r13 = current row of A */
.Ls1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2    /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm5     /* u2[i] */
    xorl %eax, %eax              /* j = 0 */
    cmpq %r15, %rax              /* guard: skip vector part if empty */
    jge .Ls1_tail
.Ls1_vec:
    vmovupd (%r13,%rax,8), %ymm3         /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm4         /* v1[j..j+3] */
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd (%r9,%rax,8), %ymm4          /* v2[j..j+3] */
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .Ls1_vec
.Ls1_tail:
    cmpq %rbp, %rax
    jge .Ls1_next
    vmovsd (%r13,%rax,8), %xmm3
    vmulsd (%rcx,%rax,8), %xmm2, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmulsd (%r9,%rax,8), %xmm5, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r13,%rax,8)
    incq %rax
    jmp .Ls1_tail
.Ls1_next:
    leaq (%r13,%rbp,8), %r13     /* next row of A */
    incq %r14
    cmpq %rbp, %r14
    jl .Ls1_row

/* ---------------- Step 2: x[i] += beta * A[j][i] * y[j] --------------- */
    xorl %r14d, %r14d            /* r = 0 */
    movq %rsi, %r13              /* r13 = current row of A */
.Ls2_row:
    vmulsd (%rbx,%r14,8), %xmm1, %xmm2   /* t = beta * y[r] */
    vbroadcastsd %xmm2, %ymm2
    xorl %eax, %eax              /* c = 0 */
    cmpq %r15, %rax              /* guard: skip vector part if empty */
    jge .Ls2_tail
.Ls2_vec:
    vmulpd (%r13,%rax,8), %ymm2, %ymm3   /* t * A[r][c..c+3] */
    vaddpd (%r11,%rax,8), %ymm3, %ymm3   /* + x[c..c+3] */
    vmovupd %ymm3, (%r11,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .Ls2_vec
.Ls2_tail:
    cmpq %rbp, %rax
    jge .Ls2_next
    vmulsd (%r13,%rax,8), %xmm2, %xmm3
    vaddsd (%r11,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rax,8)
    incq %rax
    jmp .Ls2_tail
.Ls2_next:
    leaq (%r13,%rbp,8), %r13
    incq %r14
    cmpq %rbp, %r14
    jl .Ls2_row

/* ---------------- Step 3: x[i] += z[i] -------------------------------- */
    xorl %eax, %eax
    cmpq %r15, %rax              /* guard: skip vector part if empty */
    jge .Ls3_tail
.Ls3_vec:
    vmovupd (%r11,%rax,8), %ymm3
    vaddpd (%r12,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .Ls3_vec
.Ls3_tail:
    cmpq %rbp, %rax
    jge .Ls3_done
    vmovsd (%r11,%rax,8), %xmm3
    vaddsd (%r12,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rax,8)
    incq %rax
    jmp .Ls3_tail
.Ls3_done:

/* ---------------- Step 4: w[i] += alpha * sum_j A[i][j] * x[j] -------- */
    xorl %r14d, %r14d            /* i = 0 */
    movq %rsi, %r13              /* r13 = current row of A */
.Ls4_row:
    vxorpd %ymm3, %ymm3, %ymm3   /* vector accumulator = 0 */
    xorl %eax, %eax
    cmpq %r15, %rax              /* guard: skip vector part if empty */
    jge .Ls4_reduce
.Ls4_vec:
    vmovupd (%r13,%rax,8), %ymm4         /* A[i][j..j+3] */
    vmulpd (%r11,%rax,8), %ymm4, %ymm4   /* * x[j..j+3] */
    vaddpd %ymm4, %ymm3, %ymm3
    addq $4, %rax
    cmpq %r15, %rax
    jl .Ls4_vec
.Ls4_reduce:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm4          /* low lane = sum of 4 lanes */
.Ls4_tail:
    cmpq %rbp, %rax
    jge .Ls4_store
    vmovsd (%r13,%rax,8), %xmm5
    vmulsd (%r11,%rax,8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    incq %rax
    jmp .Ls4_tail
.Ls4_store:
    vmulsd %xmm0, %xmm4, %xmm4           /* * alpha */
    vaddsd (%r10), %xmm4, %xmm4          /* + w[i] */
    vmovsd %xmm4, (%r10)
    addq $8, %r10
    leaq (%r13,%rbp,8), %r13
    incq %r14
    cmpq %rbp, %r14
    jl .Ls4_row

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size gemver, .-gemver
