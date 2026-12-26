    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4
#
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V ABI:
#   ni    -> rdi
#   nj    -> rsi
#   nk    -> rdx
#   alpha -> xmm0
#   beta  -> xmm1
#   C     -> rcx
#   A     -> r8
#   B     -> r9
#
# Register usage in body:
#   r12 : rows remaining (i counter)
#   r13 : nj
#   r14 : nk
#   rbx : current row base of C (advances by nj*8 each row)
#   rbp : current row base of A (advances by nk*8 each row)
#   r15 : linear pointer into B (traverses one full row of B per k)
#   rdi : n4 = nj & -4  (vector loop trip count in columns)
#   r10 : C column pointer
#   r11 : A element pointer A[i][k]
#   rsi : k counter
#   rdx : column loop counter
#   xmm15 : alpha (also in low lane of xmm12 usage pattern)
#   ymm13 : beta broadcast to all lanes
#   ymm12 : broadcast (alpha * A[i][k])
#
gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    movq  %rdi, %r12                 # rows remaining
    movq  %rsi, %r13                 # nj
    movq  %rdx, %r14                 # nk
    movq  %rcx, %rbx                 # C row base
    movq  %r8,  %rbp                 # A row base
    vmovsd %xmm0, %xmm15             # save alpha
    vbroadcastsd %xmm1, %ymm13       # beta broadcast
    movq  %rsi, %rdi
    andq  $-4, %rdi                  # n4 = nj - (nj % 4)
    testq %r12, %r12
    je    .Ldone

    .p2align 4
.Lrow:
    movq  %rbx, %r10                 # r10 = &C[i][0]

    # ---- pass 1: C[i][j] *= beta -------------------------------------
    movq  %rdi, %rdx                 # vector part: 4 columns at a time
.Lsv:
    testq %rdx, %rdx
    je    .Lst
    vmulpd (%r10), %ymm13, %ymm0
    vmovupd %ymm0, (%r10)
    addq  $32, %r10
    subq  $4, %rdx
    jnz   .Lsv
.Lst:
    movq  %r13, %rdx
    andq  $3, %rdx                   # scalar tail
    je    .Lkinit
.Lstl:
    vmulsd (%r10), %xmm13, %xmm0     # low lane of ymm13 == beta
    vmovsd %xmm0, (%r10)
    addq  $8, %r10
    decq  %rdx
    jnz   .Lstl

    # ---- pass 2: C[i][j] += (alpha * A[i][k]) * B[k][j] ---------------
.Lkinit:
    movq  %r9,  %r15                 # r15 = &B[k][0], k = 0
    xorl  %esi, %esi
    movq  %rbp, %r11                 # r11 = &A[i][0]
.Lk:
    cmpq  %r14, %rsi
    jae   .Lrowadv
    vmulsd (%r11), %xmm15, %xmm0     # xmm0 = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm12       # broadcast across ymm12
    movq  %rbx, %r10                 # r10 = &C[i][0]
    movq  %rdi, %rdx                 # vector part
.Lfv:
    testq %rdx, %rdx
    je    .Lft
    vmulpd (%r15), %ymm12, %ymm0     # t = (alpha*A[i][k]) * B[k][j..j+3]
    vaddpd (%r10), %ymm0, %ymm0      # C[i][j..j+3] = C[...] + t
    vmovupd %ymm0, (%r10)
    addq  $32, %r10
    addq  $32, %r15
    subq  $4, %rdx
    jnz   .Lfv
.Lft:
    movq  %r13, %rdx
    andq  $3, %rdx                   # scalar tail
    je    .Lknext
.Lftl:
    vmulsd (%r15), %xmm12, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmovsd %xmm0, (%r10)
    addq  $8, %r10
    addq  $8, %r15
    decq  %rdx
    jnz   .Lftl
.Lknext:
    incq  %rsi
    addq  $8, %r11                   # next A element
    jmp   .Lk

.Lrowadv:
    leaq  (%rbx,%r13,8), %rbx        # advance C row base by nj*8
    leaq  (%rbp,%r14,8), %rbp        # advance A row base by nk*8
    decq  %r12
    jnz   .Lrow

.Ldone:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size gemm, .-gemm
