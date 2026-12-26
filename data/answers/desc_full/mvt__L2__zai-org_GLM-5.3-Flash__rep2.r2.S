# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]    (x1 = x1 + A   * y_1)
#   x2[i] += sum_j A[j*n + i] * y_2[j]    (x2 = x2 + A^T * y_2)
#
# System V AMD64 calling convention:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register map:
#   rbx = n, r12 = A, r13 = y_1, r14 = y_2, r15 = x2, rdi = x1
#
# GNU assembler, AT&T syntax.

    .text
    .globl mvt
    .p2align 4
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rbx            # rbx = n
    movq  %r9,  %r12            # r12 = A (base)
    movq  %rcx, %r13            # r13 = y_1 (base)
    movq  %r8,  %r14            # r14 = y_2 (base)
    movq  %rdx, %r15            # r15 = x2 (base)
    movq  %rsi, %rdi            # rdi = x1 (base)

    # ------------------------------------------------------------------
    # Part 1: x1[i] += dot-product of row i of A with y_1
    # ------------------------------------------------------------------
    xorl  %eax, %eax            # rax = i = 0
.Lx1_outer:
    # row pointer: A + i*n
    movq  %rax, %r10
    imulq %rbx, %r10
    leaq  (%r12,%r10,8), %rsi   # rsi = row pointer
    movq  %r13, %rcx            # rcx = y_1 pointer (reset per row)
    movq  %rbx, %rdx            # rdx = remaining element count
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator = 0
    vxorpd %xmm5, %xmm5, %xmm5  # scalar tail accumulator = 0

.Lx1_vec:
    cmpq  $4, %rdx
    jl    .Lx1_tail
    vmovupd (%rsi), %ymm0       # A row chunk
    vmovupd (%rcx), %ymm2       # y_1 chunk
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    addq  $32, %rsi
    addq  $32, %rcx
    subq  $4, %rdx
    jmp   .Lx1_vec

.Lx1_tail:
    testq %rdx, %rdx
    jz    .Lx1_hsum
.Lx1_sloop:
    vmovsd (%rsi), %xmm0        # A[i,j]
    vmulsd (%rcx), %xmm0, %xmm0 # * y_1[j]
    vaddsd %xmm0, %xmm5, %xmm5  # accumulate tail into separate scalar acc
    addq  $8, %rsi
    addq  $8, %rcx
    decq  %rdx
    jnz   .Lx1_sloop

.Lx1_hsum:
    # horizontal sum of ymm1 -> total in low 64 bits of xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1  # add the scalar tail sum
    # x1[i] += total
    vaddsd (%rdi), %xmm1, %xmm0
    vmovsd %xmm0, (%rdi)
    addq  $8, %rdi
    incq  %rax
    cmpq  %rbx, %rax
    jl    .Lx1_outer

    # ------------------------------------------------------------------
    # Part 2: x2[i] += A[j*n + i] * y_2[j]  (A^T * y_2)
    # Implemented row-wise over A: for each j, scale row j of A by
    # y_2[j] and add it element-wise into x2.
    # ------------------------------------------------------------------
    xorl  %eax, %eax            # rax = j = 0
.Lx2_outer:
    vbroadcastsd (%r14,%rax,8), %ymm3   # ymm3 = y_2[j] in all lanes
    # row pointer: A + j*n
    movq  %rax, %r10
    imulq %rbx, %r10
    leaq  (%r12,%r10,8), %r11   # r11 = A row j pointer
    movq  %r15, %r10            # r10 = x2 pointer (reset per row)
    movq  %rbx, %rdx            # rdx = remaining element count

.Lx2_vec:
    cmpq  $4, %rdx
    jl    .Lx2_tail
    vmovupd (%r10), %ymm0       # x2 chunk
    vmovupd (%r11), %ymm2       # A row chunk
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq  $32, %r10
    addq  $32, %r11
    subq  $4, %rdx
    jmp   .Lx2_vec

.Lx2_tail:
    testq  %rdx, %rdx
    jz    .Lx2_next
.Lx2_sloop:
    vmovsd (%r11), %xmm0        # A[j*n + i]
    vmulsd %xmm3, %xmm0, %xmm0  # * y_2[j]  (low lane of ymm3 == y_2[j])
    vaddsd (%r10), %xmm0, %xmm0 # + x2[i]
    vmovsd %xmm0, (%r10)
    addq  $8, %r10
    addq  $8, %r11
    decq  %rdx
    jnz   .Lx2_sloop

.Lx2_next:
    incq  %rax
    cmpq  %rbx, %rax
    jl    .Lx2_outer

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
