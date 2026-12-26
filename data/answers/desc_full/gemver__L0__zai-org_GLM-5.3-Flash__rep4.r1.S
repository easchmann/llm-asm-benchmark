# gemver - x86-64 System V, GNU assembler (AT&T syntax)
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer args: n=rdi, A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9
# Stack args (at entry): w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)
# Float args: alpha=xmm0, beta=xmm1

    .text
    .p2align 4
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes): w=56(%rsp), x=64(%rsp), y=72(%rsp), z=80(%rsp)

    # r13 = n, rbp = A, rbx = u1, r14 = v1, r12 = u2, r15 = v2
    movq    %rdi, %r13
    movq    %rsi, %rbp
    movq    %rdx, %rbx
    movq    %rcx, %r14
    movq    %r8,  %r12
    movq    %r9,  %r15

    # alpha stays in %xmm0, beta stays in %xmm1 throughout.

# ------------------------------------------------------------------
# Pass 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
# (exact order: (A + u1[i]*v1[j]) + u2[i]*v2[j])
# ------------------------------------------------------------------
    xorl    %eax, %eax
.Lp1row:
    cmpq    %r13, %rax
    jge     .Lp1done
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi       # A row i
    vmovddup (%rbx,%rax,8), %xmm2     # broadcast u1[i]
    vmovddup (%r12,%rax,8), %xmm3     # broadcast u2[i]
    movq    %r14, %rdx                # v1 pointer
    movq    %r15, %rdi                # v2 pointer
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp1tail
.Lp1vec:
    vmovupd (%rsi), %xmm4             # A[i][j..j+3]
    vmulpd  (%rdx), %xmm2, %xmm5      # u1[i]*v1[j..j+3]
    vaddpd  %xmm5, %xmm4, %xmm4       # A + u1v1
    vmulpd  (%rdi), %xmm3, %xmm5      # u2[i]*v2[j..j+3]
    vaddpd  %xmm5, %xmm4, %xmm4       # + u2v2
    vmovupd %xmm4, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lp1vec
.Lp1tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp1next
.Lp1sca:
    vmovsd  (%rsi), %xmm4             # A
    vmulsd  (%rdx), %xmm2, %xmm5      # u1[i]*v1
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%rdi), %xmm3, %xmm5      # u2[i]*v2
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lp1sca
.Lp1next:
    incq    %rax
    jmp     .Lp1row
.Lp1done:

# ------------------------------------------------------------------
# Pass 2: x[i] = x[i] + beta * A[j][i] * y[j]
# Reordered as: for j: for i: x[i] += beta * A[j][i] * y[j]
# (each x[i] still accumulates in increasing j order)
# ------------------------------------------------------------------
    movq    64(%rsp), %rbx            # x
    movq    72(%rsp), %r14            # y
    vmovddup %xmm1, %xmm2             # broadcast beta into both lanes
    xorl    %edx, %edx
.Lp2j:
    cmpq    %r13, %rdx
    jge     .Lp2done
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi       # A row j
    vmovddup (%r14,%rdx,8), %xmm3     # broadcast y[j]
    movq    %rbx, %r15                # x pointer
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp2tail
.Lp2vec:
    vmulpd  (%rsi), %xmm2, %xmm4      # beta * A[j][i..i+3]
    vmulpd  %xmm3, %xmm4, %xmm4       # * y[j]
    vaddpd  (%r15), %xmm4, %xmm4      # + x[i..i+3]
    vmovupd %xmm4, (%r15)
    addq    $32, %rsi
    addq    $32, %r15
    decq    %rcx
    jnz     .Lp2vec
.Lp2tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp2next
.Lp2sca:
    vmulsd  (%rsi), %xmm2, %xmm4      # beta * A[j][i]
    vmulsd  %xmm3, %xmm4, %xmm4       # * y[j]
    vaddsd  (%r15), %xmm4, %xmm4      # + x[i]
    vmovsd  %xmm4, (%r15)
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rcx
    jnz     .Lp2sca
.Lp2next:
    incq    %rdx
    jmp     .Lp2j
.Lp2done:

# ------------------------------------------------------------------
# Pass 3: x[i] = x[i] + z[i]
# ------------------------------------------------------------------
    movq    %rbx, %rsi                # x
    movq    80(%rsp), %rdx            # z
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp3tail
.Lp3vec:
    vmovupd (%rsi), %xmm4
    vaddpd  (%rdx), %xmm4, %xmm4
    vmovupd %xmm4, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lp3vec
.Lp3tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp3done
.Lp3sca:
    vmovsd  (%rsi), %xmm4
    vaddsd  (%rdx), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lp3sca
.Lp3done:

# ------------------------------------------------------------------
# Pass 4: w[i] = w[i] + alpha * A[i][j] * x[j]
# (exact per-term order: (alpha * A[i][j]) * x[j])
# ------------------------------------------------------------------
    movq    56(%rsp), %rdx            # w
    xorl    %eax, %eax
.Lp4i:
    cmpq    %r13, %rax
    jge     .Ldone
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi       # A row i
    vmovddup %xmm0, %xmm7             # broadcast alpha into both lanes
    movq    %rbx, %r15                # x pointer
    vpxor   %xmm6, %xmm6, %xmm6       # accumulator
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp4tail
.Lp4vec:
    vmulpd  (%rsi), %xmm7, %xmm4      # alpha * A[i][j..j+3]
    vmulpd  (%r15), %xmm4, %xmm4      # * x[j..j+3]
    vaddpd  %xmm4, %xmm6, %xmm6
    addq    $32, %rsi
    addq    $32, %r15
    decq    %rcx
    jnz     .Lp4vec
.Lp4tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp4hsum
.Lp4sca:
    vmulsd  (%rsi), %xmm7, %xmm4      # alpha * A[i][j]
    vmulsd  (%r15), %xmm4, %xmm4      # * x[j]
    vaddsd  %xmm4, %xmm6, %xmm6
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rcx
    jnz     .Lp4sca
.Lp4hsum:
    vunpckhpd %xmm6, %xmm6, %xmm5     # high lane
    vaddsd  %xmm5, %xmm6, %xmm6       # horizontal sum
    vaddsd  (%rdx), %xmm6, %xmm6      # + w[i]
    vmovsd  %xmm6, (%rdx)
    addq    $8, %rdx
    incq    %rax
    jmp     .Lp4i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
