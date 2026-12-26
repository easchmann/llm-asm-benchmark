# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * A * B       (A: ni x nk, B: nk x nj, tmp: ni x nj, row-major)
# D    = beta*D + tmp * C   (C: nj x nl, D: ni x nl, row-major)
#
# System V AMD64:
#   ni -> %rdi   nj -> %rsi   nk -> %rdx   nl -> %rcx
#   alpha -> %xmm0   beta -> %xmm1
#   tmp -> %r8   A -> %r9   B -> 96(%rsp)   C -> 104(%rsp)   D -> 112(%rsp)

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $40, %rsp

    movsd %xmm0, (%rsp)          # save alpha
    movsd %xmm1, 8(%rsp)         # save beta
    movq  %rcx, %rbp             # rbp = nl
    movq  96(%rsp), %rbx         # rbx = B

# ------------------------------------------------------------------
# Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
# for i: zero row of tmp, then for each k: qa = alpha*A[i][k],
#        add qa * B-row into tmp row (2-wide SSE2 inner loop).
# ------------------------------------------------------------------
    xorl %r14d, %r14d            # i = 0
.Li1:
    cmpq %rdi, %r14
    jge .Lph1end
    movq %r14, %rax
    imulq %rsi, %rax             # rax = i*nj (element index)
    leaq (%r8,%rax,8), %r12      # r12 = tmp row base  (scaled by 8!)
    leaq (%r8,%rax,8), %r15      # r15 = tmp row pointer

    # zero tmp row
    movq %rsi, %rcx
    xorpd %xmm2, %xmm2
.Lz1:
    movsd %xmm2, (%r15)
    addq $8, %r15
    subq $1, %rcx
    jnz .Lz1

    xorl %r10d, %r10d            # k = 0
.Lk1:
    cmpq %rdx, %r10
    jge .Lk1e
    # qa = alpha * A[i][k]
    movq %r14, %rax
    imulq %rdx, %rax             # rax = i*nk
    addq %r10, %rax              # rax = i*nk + k
    movsd (%r9,%rax,8), %xmm0
    mulsd (%rsp), %xmm0          # alpha * A[i][k]
    unpcklpd %xmm0, %xmm0        # broadcast qa to both lanes
    # B row pointer
    movq %r10, %rax
    imulq %rsi, %rax             # rax = k*nj
    leaq (%rbx,%rax,8), %r11     # r11 = B row k       (scaled by 8!)
    # tmp row pointer
    movq %r12, %r15
    movq %rsi, %rcx              # j = nj
.Lj1:
    cmpq $2, %rcx
    jl .Ljt1
    movupd (%r11), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%r15), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%r15)
    addq $16, %r11
    addq $16, %r15
    subq $2, %rcx
    jnz .Lj1
.Ljt1:
    testq %rcx, %rcx
    jz .Lkn1
    movsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r15), %xmm1
    movsd %xmm1, (%r15)
.Lkn1:
    addq $1, %r10
    jmp .Lk1
.Lk1e:
    addq $1, %r14
    jmp .Li1
.Lph1end:

# ------------------------------------------------------------------
# Phase 2: D = beta*D + tmp * C
# for i: multiply D row by beta, then for each k: t = tmp[i][k],
#        add t * C-row into D row (2-wide SSE2 inner loop).
# ------------------------------------------------------------------
    movq 112(%rsp), %rbx         # rbx = D
    movq 104(%rsp), %r12         # r12 = C
    xorl %r14d, %r14d            # i = 0
.Li2:
    cmpq %rdi, %r14
    jge .Lend

    # D row base for this i, multiply the row by beta
    movq %r14, %rax
    imulq %rbp, %rax             # rax = i*nl
    leaq (%rbx,%rax,8), %rdx     # rdx = D row base    (scaled by 8!)
    movq %rbp, %rcx
.Lb2:
    movsd (%rdx), %xmm1
    mulsd 8(%rsp), %xmm1         # * beta
    movsd %xmm1, (%rdx)
    addq $8, %rdx
    subq $1, %rcx
    jnz .Lb2

    # tmp row base for this i
    movq %r14, %rax
    imulq %rsi, %rax             # rax = i*nj
    leaq (%r8,%rax,8), %r15      # r15 = tmp row base  (scaled by 8!)

    xorl %r10d, %r10d            # k = 0
.Lk2:
    cmpq %rsi, %r10
    jge .Lk2e
    # t = tmp[i][k], broadcast
    movsd (%r15,%r10,8), %xmm0
    unpcklpd %xmm0, %xmm0
    # C row pointer
    movq %r10, %rax
    imulq %rbp, %rax             # rax = k*nl
    leaq (%r12,%rax,8), %r11     # r11 = C row k       (scaled by 8!)
    # reset D row pointer
    movq %r14, %rax
    imulq %rbp, %rax             # rax = i*nl
    leaq (%rbx,%rax,8), %rdx     # rdx = D row base    (scaled by 8!)
    movq %rbp, %rcx              # j = nl
.Lj2:
    cmpq $2, %rcx
    jl .Ljt2
    movupd (%r11), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rdx), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rdx)
    addq $16, %r11
    addq $16, %rdx
    subq $2, %rcx
    jnz .Lj2
.Ljt2:
    testq %rcx, %rcx
    jz .Lkn2
    movsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)
.Lkn2:
    addq $1, %r10
    jmp .Lk2
.Lk2e:
    addq $1, %r14
    jmp .Li2
.Lend:
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
