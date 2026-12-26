# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64: ni=rdi nj=rsi nk=rdx nl=rcx alpha=xmm0 beta=xmm1
#                 tmp=r8 A=r9 B=[rsp+8] C=[rsp+16] D=[rsp+24]
#
# tmp = alpha*A*B   (ni x nk  *  nk x nj  ->  ni x nj)
# D   = tmp*C + beta*D   (ni x nj * nj x nl -> ni x nl)

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx              # rbx = nj
    movq    %rdx, %rbp              # rbp = nk
    movq    %rcx, %r14              # r14 = nl (needed in phase 2)
    movq    %rdi, %r13              # r13 = ni
    movq    %r8,  %r15              # r15 = tmp (row walker)
    # r9 = A (row walker)
    movq    56(%rsp), %r8           # r8 = B (stack arg, +48 for 6 pushes)
    movq    %rbx, %r10
    shlq    $3, %r10                # r10 = nj*8  (B row stride / tmp row stride)
    movq    %rbp, %r11
    shlq    $3, %r11                # r11 = nk*8  (A row stride)

    vmovapd %xmm1, %xmm3            # keep beta safely in xmm3
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (xmm0 still holds alpha scalar)

# ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq    %r13, %rdi              # i = ni
.Li1:
    movq    %r8,  %rdx              # rdx = B + j*8 chunk base pointer
    movq    %rbx, %rsi
    shrq    $2, %rsi                # number of 4-column chunks of nj
.Lchunk1:
    testq   %rsi, %rsi
    je      .Ltail1
    movq    %rbp, %rcx              # k = nk
    movq    %rdx, %rax              # rax -> B[k, j..j+3] (advance r10 per k)
    movq    %r9,  %r12              # r12 -> A[i,k]      (advance 8 per k)
    vxorpd  %ymm1, %ymm1, %ymm1     # acc = 0
.Lk1:
    vbroadcastsd (%r12), %ymm2
    vmulpd  (%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    %r10, %rax
    addq    $8, %r12
    decq    %rcx
    jne     .Lk1
    vmulpd  %ymm0, %ymm1, %ymm1     # acc *= alpha
    vmovupd %ymm1, (%r15)
    addq    $32, %r15
    addq    $32, %rdx               # next 4-column chunk of B
    decq    %rsi
    jne     .Lchunk1
.Ltail1:                            # nj % 4 remaining columns (scalar)
    movq    %rbx, %rsi
    andq    $3, %rsi
.Ltailc1:
    testq   %rsi, %rsi
    je      .Lrowd1
    movq    %rbp, %rcx
    movq    %rdx, %rax              # rax -> B[k, j] (stride nj*8)
    movq    %r9,  %r12
    vxorpd  %xmm1, %xmm1, %xmm1     # acc = 0
.Lk2:
    vmovsd  (%rax), %xmm2
    vmulsd  (%r12), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    %r10, %rax
    addq    $8, %r12
    decq    %rcx
    jne     .Lk2
    vmulsd  %xmm0, %xmm1, %xmm1     # acc *= alpha
    vmovsd  %xmm1, (%r15)
    addq    $8, %r15
    addq    $8, %rdx
    decq    %rsi
    jne     .Ltailc1
.Lrowd1:
    addq    %r11, %r9               # next row of A
    decq    %rdi
    jne     .Li1

# ---------------- Phase 2: D = tmp * C + beta * D ----------------
    movq    %r13, %rax
    imulq   %r10, %rax
    subq    %rax, %r15              # r15 = tmp base again
    movq    64(%rsp), %r8           # r8 = C base
    movq    72(%rsp), %rbp          # rbp = D (row walker)
    movq    %r14, %r11
    shlq    $3, %r11                # r11 = nl*8 (C row stride / D row stride)
    movq    %rbx, %r9
    imulq   %r11, %r9               # r9 = nj*nl*8 (C column-walk correction)
    vbroadcastsd %xmm3, %ymm0        # ymm0 = beta (xmm3 keeps beta scalar)
    movq    %r13, %rdi              # i = ni
.Li2:
    movq    %rbp, %rax              # rax -> D[i, l..l+3]
    movq    %r8,  %rdx              # rdx -> C[j, l..l+3] chunk pointer
    movq    %r14, %rsi
    shrq    $2, %rsi                # number of 4-column chunks of nl
.Lchunk2:
    testq   %rsi, %rsi
    je      .Ltail2
    vmulpd  (%rax), %ymm0, %ymm1    # acc = beta * D[i, l..l+3]
    movq    %rbx, %rcx              # j = nj
    movq    %r15, %r12              # r12 -> tmp[i,j] (advance 8 per j)
.Lj2:
    vbroadcastsd (%r12), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $8, %r12
    addq    %r11, %rdx
    decq    %rcx
    jne     .Lj2
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    subq    %r9, %rdx               # undo column walk: rdx = C + l*8
    addq    $32, %rdx               # next 4-column chunk
    decq    %rsi
    jne     .Lchunk2
.Ltail2:                            # nl % 4 remaining columns (scalar)
    movq    %r14, %rsi
    andq    $3, %rsi
.Ltailc2:
    testq   %rsi, %rsi
    je      .Lrowd2
    vmulsd  (%rax), %xmm3, %xmm1    # acc = beta * D[i,l]
    movq    %rbx, %rcx
    movq    %r15, %r12              # r12 -> tmp[i,j]
.Lj3:
    vmovsd  (%r12), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r12
    addq    %r11, %rdx
    decq    %rcx
    jne     .Lj3
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    subq    %r9, %rdx
    addq    $8, %rdx
    decq    %rsi
    jne     .Ltailc2
.Lrowd2:
    addq    %r10, %r15              # next row of tmp
    addq    %r11, %rbp              # next row of D
    decq    %rdi
    jne     .Li2

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
