# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Integer args: rdi=ni rsi=nj rdx=nk rcx=nl, r8=tmp, r9=A,
#               stack: B, C, D. FP args: xmm0=alpha, xmm1=beta.
# Uses AVX (256-bit) with scalar tails; no AVX-512, no calls.

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    # Stack layout inside the function (return address at rsp+80):
    #   locals:   rsp+0  : tmp base
    #             rsp+8  : D   base
    #             rsp+16 : B   base
    #             rsp+24 : C   base
    #   stack args (after 6 pushes = 48 bytes + 32 byte sub):
    #             rsp+88 : B     (7th integer arg)
    #             rsp+96 : C     (8th)
    #             rsp+104: D     (9th)

    mov    %rdi, %r13                     # r13 = ni
    mov    %rsi, %r14                     # r14 = nj
    mov    %rdx, %r15                     # r15 = nk
    mov    %rcx, %rbx                     # rbx = nl
    mov    %r9, %rbp                      # rbp = A base
    mov    %r8, (%rsp)                    # save tmp base

    mov    88(%rsp), %rax
    mov    %rax, 16(%rsp)                 # save B base
    mov    96(%rsp), %rax
    mov    %rax, 24(%rsp)                 # save C base
    mov    104(%rsp), %rax
    mov    %rax, 8(%rsp)                  # save D base

    vbroadcastsd %xmm0, %ymm15            # alpha in all lanes
    vbroadcastsd %xmm1, %ymm14            # beta  in all lanes

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    vxorpd %ymm0, %ymm0, %ymm0            # ymm0 = 0.0

    xor    %r12, %r12                     # i = 0
.Li1:
    cmp    %r13, %r12
    jge    .Lphi2

    # rdi = A + i*nk   (row i of A)
    mov    %r12, %rax
    imul   %r15, %rax
    lea    (%rbp,%rax,8), %rdi

    # r9 = tmp + i*nj  (row base of tmp for row i)
    mov    %r12, %rax
    imul   %r14, %rax
    mov    (%rsp), %r9
    lea    (%r9,%rax,8), %r9

    # zero tmp row i (cursor rsi)
    mov    %r14, %rcx
    mov    %r9, %rsi
.Lz1:
    cmp    $4, %rcx
    jb     .Lzt1
    vmovupd %ymm0, (%rsi)
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lz1
.Lzt1:
    test   %rcx, %rcx
    jz     .Lzk1
    vmovsd %xmm0, (%rsi)
    add    $8, %rsi
    dec    %rcx
    jmp    .Lzt1
.Lzk1:

    xor    %r10, %r10                     # k = 0
.Lk1:
    cmp    %r15, %r10
    jge    .Lkd1

    mov    %r9, %rsi                      # reset tmp row cursor for this k

    # ymm2 = broadcast(alpha * A[i][k])
    vmovsd (%rdi,%r10,8), %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # rdx = B + k*nj  (row k of B)
    mov    %r10, %rax
    imul   %r14, %rax
    mov    16(%rsp), %rdx
    lea    (%rdx,%rax,8), %rdx

    # tmp row (rsi) += (alpha*A[i][k]) * B[k][:]
    mov    %r14, %rcx
.Lj1:
    cmp    $4, %rcx
    jb     .Ljt1
    vmovupd (%rdx), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd (%rsi), %ymm3
    vaddpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add    $32, %rdx
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lj1
.Ljt1:
    test   %rcx, %rcx
    jz     .Ljd1
    vmovsd (%rdx), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd (%rsi), %xmm3
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add    $8, %rdx
    add    $8, %rsi
    jmp    .Ljd1
.Ljd1:
    inc    %r10
    jmp    .Lk1
.Lkd1:
    inc    %r12
    jmp    .Li1

    # ---------------- Phase 2: D = beta*D + tmp * C ----------------
.Lphi2:
    xor    %r12, %r12                     # i = 0
.Li2:
    cmp    %r13, %r12
    jge    .Ldone

    # rdi = D + i*nl   (row i of D)
    mov    %r12, %rax
    imul   %rbx, %rax
    mov    8(%rsp), %rdi
    lea    (%rdi,%rax,8), %rdi

    # D row *= beta
    mov    %rbx, %rcx
    mov    %rdi, %rsi
.Lb2:
    cmp    $4, %rcx
    jb     .Lbt2
    vmovupd (%rsi), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lb2
.Lbt2:
    test   %rcx, %rcx
    jz     .Lbd2
    vmovsd (%rsi), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add    $8, %rsi
    dec    %rcx
    jmp    .Lbt2
.Lbd2:

    xor    %r10, %r10                     # k = 0
.Lk2:
    cmp    %r14, %r10
    jge    .Lkd2

    mov    %rdi, %rsi                     # reset D row cursor for this k

    # ymm2 = broadcast(tmp[i][k])
    mov    %r12, %rax
    imul   %r14, %rax
    add    %r10, %rax
    mov    (%rsp), %rdx
    lea    (%rdx,%rax,8), %rdx
    vmovsd (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r8 = C + k*nl   (row k of C)
    mov    %r10, %rax
    imul   %rbx, %rax
    mov    24(%rsp), %r8
    lea    (%r8,%rax,8), %r8

    # D row (rsi) += tmp[i][k] * C[k][:]
    mov    %rbx, %rcx
.Lj2:
    cmp    $4, %rcx
    jb     .Ljt2
    vmovupd (%r8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd (%rsi), %ymm0
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add    $32, %r8
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lj2
.Ljt2:
    test   %rcx, %rcx
    jz     .Ljd2
    vmovsd (%r8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd (%rsi), %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add    $8, %r8
    add    $8, %rsi
    dec    %rcx
    jmp    .Ljt2
.Ljd2:
    inc    %r10
    jmp    .Lk2
.Lkd2:
    inc    %r12
    jmp    .Li2

.Ldone:
    vzeroupper
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
