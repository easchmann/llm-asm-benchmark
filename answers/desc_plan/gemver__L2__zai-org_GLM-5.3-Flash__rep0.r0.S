/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * Phase 2: x[j]    += z[j],  then x[j] += beta * sum_i A[i][j]*y[i]
 *                  (done as x[j] += t_i * A[i][j], t_i = beta*y[i])
 * Phase 3: w[i]    += alpha * sum_j A[i][j]*x[j]
 *
 * GNU AS, AT&T syntax, System V x86-64. AVX/AVX2 + FMA3, no AVX-512.
 */
    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    /* Stack args (SysV): after return address:
       8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z.
       Load these BEFORE pushing callee-saved registers.            */
    movq    8(%rsp), %r11          /* r11 = w                        */
    movq    16(%rsp), %r12         /* r12 = x                        */
    movq    24(%rsp), %r13         /* r13 = y                        */
    movq    %rdi, %r14             /* r14 = n                        */
    movq    %rsi, %r15             /* r15 = A base                   */
    movq    %r14, %r10
    shlq    $3, %r10               /* r10 = 8n : row stride in bytes */
    movq    %r14, %rdi
    andq    $-4, %rdi
    shlq    $3, %rdi               /* rdi = V = (n & ~3)*8 : vector  */
                                   /* part of a row, in bytes        */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* After 6 pushes: z is at 80(%rsp).                            */

/* ================= Phase 1 : A += u1 v1^T + u2 v2^T =============== */
    movq    %rdx, %rbx             /* rbx = u1 (walks)               */
    movq    %r14, %rdx             /* rdx = outer counter            */
    movq    %r15, %rbp             /* rbp = current A row            */
    /* rcx = v1, r8 = u2 (walks), r9 = v2 as passed in               */
.Lp1row:
    vmovsd  (%rbx), %xmm2          /* u1[i]                          */
    vbroadcastsd %xmm2, %ymm4
    vmovsd  (%r8), %xmm3           /* u2[i]                          */
    vbroadcastsd %xmm3, %ymm5
    addq    $8, %rbx
    addq    $8, %r8
    xorl    %esi, %esi             /* rsi = byte offset in row      */
.Lp1vec:
    cmpq    %rdi, %rsi
    jae     .Lp1tail
    vmovupd (%rbp,%rsi), %ymm6
    vmovupd (%rcx,%rsi), %ymm7
    vmovupd (%r9,%rsi), %ymm8
    vfmadd231pd %ymm7, %ymm4, %ymm6    /* A += u1[i]*v1[j]           */
    vfmadd231pd %ymm8, %ymm5, %ymm6    /* A += u2[i]*v2[j]           */
    vmovupd %ymm6, (%rbp,%rsi)
    addq    $32, %rsi
    jmp     .Lp1vec
.Lp1tail:
    cmpq    %r10, %rsi
    jae     .Lp1done
    vmovsd  (%rbp,%rsi), %xmm6
    vmovsd  (%rcx,%rsi), %xmm7
    vmovsd  (%r9,%rsi), %xmm8
    vfmadd231sd %xmm7, %xmm2, %xmm6
    vfmadd231sd %xmm8, %xmm3, %xmm6
    vmovsd  %xmm6, (%rbp,%rsi)
    addq    $8, %rsi
    jmp     .Lp1tail
.Lp1done:
    addq    %r10, %rbp
    decq    %rdx
    jnz     .Lp1row

/* ================= Phase 2 : x += beta A^T y + z ================== */
    movq    %r14, %rdx
    movq    %r13, %rbx             /* rbx = y (walks)                */
    movq    %r15, %rbp             /* rbp = current A row            */

    /* first: x[j] += z[j] elementwise */
    movq    80(%rsp), %rax         /* rax = z                        */
    xorl    %esi, %esi
.Lzvec:
    cmpq    %rdi, %rsi
    jae     .Lztail
    vmovupd (%r12,%rsi), %ymm2
    vaddpd  (%rax,%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rsi)
    addq    $32, %rsi
    jmp     .Lzvec
.Lztail:
    cmpq    %r10, %rsi
    jae     .Lzdone
    vmovsd  (%r12,%rsi), %xmm2
    vaddsd  (%rax,%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rsi)
    addq    $8, %rsi
    jmp     .Lztail
.Lzdone:

    /* then: x[j] += t_i * A[i][j]  with  t_i = beta*y[i]            */
.Lp2row:
    vmovsd  (%rbx), %xmm2          /* y[i]                           */
    vmulsd  %xmm1, %xmm2, %xmm2    /* t = beta*y[i]  (xmm1 = beta)   */
    vbroadcastsd %xmm2, %ymm0
    addq    $8, %rbx
    xorl    %esi, %esi
.Lp2vec:
    cmpq    %rdi, %rsi
    jae     .Lp2tail
    vmovupd (%r12,%rsi), %ymm3     /* x chunk                        */
    vmovupd (%rbp,%rsi), %ymm4     /* A[i][j..] chunk (updated A)    */
    vfmadd231pd %ymm4, %ymm0, %ymm3    /* x += t * A                 */
    vmovupd %ymm3, (%r12,%rsi)
    addq    $32, %rsi
    jmp     .Lp2vec
.Lp2tail:
    cmpq    %r10, %rsi
    jae     .Lp2done
    vmovsd  (%r12,%rsi), %xmm3
    vmovsd  (%rbp,%rsi), %xmm4
    vfmadd231sd %xmm4, %xmm2, %xmm3
    vmovsd  %xmm3, (%r12,%rsi)
    addq    $8, %rsi
    jmp     .Lp2tail
.Lp2done:
    addq    %r10, %rbp
    decq    %rdx
    jnz     .Lp2row

/* ================= Phase 3 : w += alpha * A x ===================== */
    movq    %r14, %rdx
    movq    %r11, %rbx             /* rbx = w (walks)                */
    movq    %r15, %rbp             /* rbp = current A row            */
.Lp3row:
    vpxor   %xmm2, %xmm2, %xmm2    /* zero accumulator (all of ymm2) */
    xorl    %esi, %esi
.Lp3vec:
    cmpq    %rdi, %rsi
    jae     .Lp3tail
    vmovupd (%rbp,%rsi), %ymm3
    vmovupd (%r12,%rsi), %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm2    /* acc += A[i][j]*x[j]        */
    addq    $32, %rsi
    jmp     .Lp3vec
.Lp3tail:
    cmpq    %r10, %rsi
    jae     .Lp3red
    vmovsd  (%rbp,%rsi), %xmm3
    vmovsd  (%r12,%rsi), %xmm4
    vfmadd231sd %xmm4, %xmm3, %xmm2
    addq    $8, %rsi
    jmp     .Lp3tail
.Lp3red:
    /* horizontal reduction of the 4-lane accumulator               */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2    /* [p0+p2, p1+p3]                 */
    vpermilpd $1, %xmm2, %xmm3     /* [p1+p3, p0+p2]                 */
    vaddsd  %xmm3, %xmm2, %xmm2    /* full dot product               */
    vmulsd  %xmm0, %xmm2, %xmm2    /* * alpha                        */
    vaddsd  (%rbx), %xmm2, %xmm2   /* + w[i]                         */
    vmovsd  %xmm2, (%rbx)
    addq    $8, %rbx
    addq    %r10, %rbp
    decq    %rdx
    jnz     .Lp3row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver
