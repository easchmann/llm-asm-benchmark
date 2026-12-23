# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each i in [0, n):
#   tmp[i] = sum_j A[i*n + j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * sum_j B[i*n + j] * x[j]
#
# Inner product is computed 4 lanes at a time with AVX ymm accumulators,
# with a scalar SSE tail for the remaining j (n % 4) elements.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl gesummv

# Register allocation (Callee-saved ones are preserved by saving/restoring):
#   rbx : n
#   r12 : running pointer into current row of A
#   r13 : running pointer into current row of B
#   r14 : running pointer into tmp
#   r15 : vector loop limit (n rounded down to multiple of 4)
#   rdi : row index i (loop counter)
#   rdx : (unused after setup)
#   rcx : (unused after setup)
#   r8  : passed as tmp into r14
#   r9  : x (kept)
#   r11 : running pointer into y (from stack argument)
#   rax : inner loop index j / scratch
#   ymm0: alpha broadcast, ymm1: beta broadcast
#   ymm2: A*x accumulator, ymm3: B*x accumulator
#   ymm4/ymm5, xmm4/xmm5: scratch

gesummv:
    # y is the first stack argument (8(%rsp) before any pushes)
    mov    8(%rsp), %r11

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %rbx            # n
    mov    %rdx, %r12            # A base (row pointer)
    mov    %rcx, %r13            # B base (row pointer)
    mov    %r8,  %r14            # tmp pointer

    # Broadcast alpha (xmm0) and beta (xmm1) to all lanes of ymm0/ymm1.
    vmovddup  %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovddup  %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    # r15 = n & ~3  (number of elements covered by the vector loop)
    mov    %rbx, %r15
    and    $-4, %r15

    xor    %edi, %edi            # i = 0

.row_loop:
    # Zero accumulators for this row.
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xor    %eax, %eax            # j = 0

    # ---- Vector inner loop: 4 j's at a time -------------------------------
    cmp    %r15, %rax
    jge    .tail_check
.vloop:
    vmovupd  (%r9,%rax,8),  %ymm4        # x[j..j+3]
    vmovupd  (%r12,%rax,8), %ymm5        # A[i][j..j+3]
    vmulpd   %ymm4, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm2, %ymm2        # tmpAcc += A*x
    vmovupd  (%r13,%rax,8), %ymm5        # B[i][j..j+3]
    vmulpd   %ymm4, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm3, %ymm3        # yAcc += B*x
    add      $4, %rax
    cmp      %r15, %rax
    jl       .vloop

    # ---- Scalar tail loop for remaining j (n % 4 elements) ----------------
.tail_check:
    cmp    %rbx, %rax
    jge    .reduce
.sloop:
    vmovsd   (%r9,%rax,8),  %xmm4        # x[j]
    vmulsd   (%r12,%rax,8), %xmm4, %xmm4 # x[j] * A[i][j]
    vaddsd   %xmm4, %xmm2, %xmm2
    vmovsd   (%r9,%rax,8),  %xmm4        # x[j]
    vmulsd   (%r13,%rax,8), %xmm4, %xmm4 # x[j] * B[i][j]
    vaddsd   %xmm4, %ymm3, %xmm4
    vaddsd   %xmm4, %xmm3, %xmm3
    inc      %rax
    cmp      %rbx, %rax
    jl       .sloop

    # ---- Horizontal reductions -------------------------------------------
.reduce:
    vextractf128 $1, %ymm2, %xmm5        # high half of A accumulator
    vaddpd   %xmm5, %xmm2, %xmm2         # [t0+t1, t2+t3]
    vhaddpd  %xmm2, %xmm2, %xmm2         # low lane = sum of all 4 partials

    vextractf128 $1, %ymm3, %xmm5        # high half of B accumulator
    vaddpd   %xmm5, %xmm3, %xmm3
    vhaddpd  %xmm3, %xmm3, %xmm3

    # Store tmp[i] (raw A*x dot product).
    vmovsd   %xmm2, (%r14)

    # y[i] = alpha * tmp[i] + beta * (B*x dot product)
    vmulsd   %xmm2, %xmm0, %xmm4         # alpha * tmp[i]
    vmulsd   %xmm3, %xmm1, %xmm5         # beta  * Bx
    vaddsd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm4, (%r11)               # y[i]

    # ---- Advance pointers, next row --------------------------------------
    add      $8, %r14                    # tmp++
    add      $8, %r11                    # y++
    mov      %rbx, %rax
    shl      $3, %rax                    # n * 8
    add      %rax, %r12                  # A += n
    add      %rax, %r13                  # B += n

    inc      %edi
    cmp      %rbx, %edi
    jl       .row_loop

    vzeroupper
    pop      %r15
    pop      %r14
    pop      %r13
    pop      %r12
    pop      %rbx
    ret

    .type gesummv, @function
    .size gesummv, .-gesummv
