# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# 8(%rsp)  = tmp   (at entry, before any push)
# 16(%rsp) = A
# 24(%rsp) = B
# 32(%rsp) = C
# 40(%rsp) = D

.text
.globl mm2
.type mm2,@function
mm2:
    # Load stack args before touching rsp
    mov 8(%rsp), %r8     # tmp
    mov 16(%rsp), %r9    # A
    mov 24(%rsp), %r10   # B
    mov 32(%rsp), %r11   # C
    mov 40(%rsp), %rax   # D

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Need a place to keep ni, nj, nk, nl, alpha, beta, and pointers across the whole function.
    # Allocate space on stack.
    sub $48, %rsp
    # layout:
    # 0(%rsp)  = ni
    # 8(%rsp)  = nj
    # 16(%rsp) = nk
    # 24(%rsp) = nl
    # 32(%rsp) = alpha
    # 40(%rsp) = beta
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    movsd %xmm0, 32(%rsp)
    movsd %xmm1, 40(%rsp)

    # pointers: r8=tmp, r9=A, r10=B, r11=C, rax=D -> move D to r12
    mov %rax, %r12       # D base

    # ---- First loop nest: compute tmp ----
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     tmp[i*nj+j] = 0
    #     for k in 0..nk-1:
    #       tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]

    mov 0(%rsp), %rdi    # ni
    mov 8(%rsp), %rsi    # nj
    mov 16(%rsp), %rdx   # nk
    vmovsd 32(%rsp), %xmm8   # alpha

    xor %r13, %r13          # i = 0
.Louter1:
    cmp %rdi, %r13
    jge .Ldone1

    # rowA = A + i*nk
    mov %r13, %rax
    imul %rdx, %rax         # i*nk
    lea (%r9,%rax,8), %r14  # r14 = &A[i*nk]

    # rowTmp = tmp + i*nj
    mov %r13, %rbx
    imul %rsi, %rbx          # i*nj
    lea (%r8,%rbx,8), %rbx   # rbx = &tmp[i*nj]

    xor %r15, %r15           # j = 0
.Linner_j1:
    cmp %rsi, %r15
    jge .Lend_j1

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0

    xor %rcx, %rcx          # k = 0
.Linner_k1:
    cmp %rdx, %rcx
    jge .Lend_k1

    # A[i*nk + k] = *(rowA + k)
    vmovsd (%r14,%rcx,8), %xmm1
    vmulsd %xmm8, %xmm1, %xmm1       # alpha * A[i,k]

    # B[k*nj + j]
    mov %rcx, %rax
    imul %rsi, %rax          # k*nj
    add %r15, %rax           # + j
    vmovsd (%r10,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rcx
    jmp .Linner_k1
.Lend_k1:
    vmovsd %xmm0, (%rbx,%r15,8)

    inc %r15
    jmp .Linner_j1
.Lend_j1:

    inc %r13
    jmp .Louter1
.Ldone1:

    # ---- Second loop nest: update D ----
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     D[i*nl+j] *= beta
    #     for k in 0..nj-1:
    #       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]

    mov 0(%rsp), %rdi    # ni
    mov 8(%rsp), %rsi    # nj  (needed for rowTmp stride and inner k loop bound)
    mov 24(%rsp), %rcx   # nl
    vmovsd 40(%rsp), %xmm9   # beta

    xor %r13, %r13           # i = 0
.Louter2:
    cmp %rdi, %r13
    jge .Ldone2

    # rowTmp = tmp + i*nj
    mov %r13, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r14   # r14 = &tmp[i*nj]

    # rowD = D + i*nl
    mov %r13, %rbx
    imul %rcx, %rbx
    lea (%r12,%rbx,8), %rbx  # rbx = &D[i*nl]

    xor %r15, %r15           # j = 0
.Linner_j2:
    cmp %rcx, %r15
    jge .Lend_j2

    vmovsd (%rbx,%r15,8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0     # D[i,j] *= beta

    xor %rax, %rax          # k = 0
.Linner_k2:
    cmp %rsi, %rax
    jge .Lend_k2

    vmovsd (%r14,%rax,8), %xmm1   # tmp[i*nj+k]

    # C[k*nl + j]: use rdx as scratch (nk no longer needed)
    mov %rax, %rdx           # copy of k
    imul %rcx, %rdx          # k*nl
    add %r15, %rdx           # + j
    vmovsd (%r11,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rax
    jmp .Linner_k2
.Lend_k2:
    vmovsd %xmm0, (%rbx,%r15,8)

    inc %r15
    jmp .Linner_j2
.Lend_j2:

    inc %r13
    jmp .Louter2
.Ldone2:

    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm2,.-mm2
