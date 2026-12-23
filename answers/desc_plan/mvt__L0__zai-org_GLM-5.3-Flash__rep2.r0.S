# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]
#   x2[i] += sum_j A[j*n + i] * y_2[j]
#
# Part 1 is vectorized directly along j (contiguous row access).
# Part 2 uses a blocked/interchanged loop so that 4 consecutive i values
# are accumulated simultaneously, making the A access per j step a
# contiguous 4-double slice (avoids strided gathers).
#
# GNU assembler, AT&T syntax, System V AMD64, Linux.

    .text
    .globl mvt
    .type mvt, @function
mvt:
    # Save callee-saved registers (+ 8 bytes to keep RSP 16-byte aligned)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Register assignment
    movq %rdi, %rbx              # RBX = n
    movq %rsi, %r12              # R12 = x1
    movq %rdx, %r13              # R13 = x2
    movq %rcx, %r14              # R14 = y_1
    movq %r8,  %r15              # R15 = y_2
    movq %r9,  %rbp              # RBP = A

    movq %rbx, %r9
    andq $-4, %r9                # R9 = n & ~3 (vector iteration limit)

    ############################################################
    # PART 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    ############################################################
    movq %rbp, %r10              # R10 = row_base = A (row i base)
    xorl %edi, %edi              # i = 0
.Lp1_outer:
    vxorpd %ymm0, %ymm0, %ymm0   # YMM0 = 4-wide row accumulator
    vxorpd %xmm1, %xmm1, %xmm1   # XMM1 = scalar tail accumulator
    xorl %ecx, %ecx              # j = 0

.Lp1_vec:
    cmpq %r9, %rcx               # j >= limit?
    jae .Lp1_scalar_tail
    vmovupd (%r10,%rcx,8), %ymm2            # A[i][j .. j+3]
    vmulpd (%r14,%rcx,8), %ymm2, %ymm2      # * y_1[j .. j+3]
    vaddpd %ymm2, %ymm0, %ymm0              # accumulate
    addq $4, %rcx
    jmp .Lp1_vec

.Lp1_scalar_tail:
    cmpq %rbx, %rcx              # j >= n?
    jae .Lp1_finish
    vmovsd (%r10,%rcx,8), %xmm2             # A[i][j]
    vmulsd (%r14,%rcx,8), %xmm2, %xmm2      # * y_1[j]
    vaddsd %xmm2, %xmm1, %xmm1              # accumulate
    incq %rcx
    jmp .Lp1_scalar_tail

.Lp1_finish:
    # Horizontal reduction of the 4 lane sums in YMM0
    vextractf128 $1, %ymm0, %xmm2           # XMM2 = {s2, s3}
    vaddpd  %xmm2, %xmm0, %xmm0             # XMM0 = {s0+s2, s1+s3}
    vpermilpd $1, %xmm0, %xmm2              # XMM2 = {s1+s3, s0+s2}
    vaddsd  %xmm2, %xmm0, %xmm0             # XMM0 = s0+s1+s2+s3
    # Add scalar tail sum
    vaddsd  %xmm1, %xmm0, %xmm0
    # Add x1[i] and store back
    vaddsd  (%r12,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdi,8)
    # Advance row_base by n*8 bytes, next i
    leaq    (%r10,%rbx,8), %r10
    incq    %rdi
    cmpq    %rbx, %rdi
    jb      .Lp1_outer

    ############################################################
    # PART 2: x2[i] += sum_j A[j*n+i] * y_2[j]
    # Blocked: i processed 4 at a time, inner loop over j walks
    # contiguous 4-double slices A[j*n+i .. i+3].
    ############################################################
    xorl %edi, %edi              # i = 0
.Lp2_block:
    cmpq %r9, %rdi               # i >= n & ~3?
    jae .Lp2_scalar_tail
    vmovupd (%r13,%rdi,8), %ymm0            # YMM0 = x2[i .. i+3]
    leaq   (,%rdi,8), %rsi
    addq   %rbp, %rsi            # RSI = col_base = A + i*8
    xorl   %ecx, %ecx            # j = 0

.Lp2_inner:
    cmpq %rbx, %rcx              # j >= n?
    jae .Lp2_store
    vbroadcastsd (%r15,%rcx,8), %ymm1       # y_2[j] in all lanes
    vmovupd (%rsi), %ymm2                   # A[j][i .. i+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    leaq   (%rsi,%rbx,8), %rsi   # col_base += n*8 (next matrix row)
    incq   %rcx
    jmp .Lp2_inner

.Lp2_store:
    vmovupd %ymm0, (%r13,%rdi,8)
    addq $4, %rdi
    jmp .Lp2_block

    # Scalar tail for i = (n & ~3) .. n-1
.Lp2_scalar_tail:
    cmpq %rbx, %rdi              # i >= n?
    jae .Lp2_done
    vmovsd (%r13,%rdi,8), %xmm0             # XMM0 = x2[i]
    movq  %rdi, %rsi
    shlq  $3, %rsi
    addq  %rbp, %rsi             # RSI = col_base = A + i*8
    xorl  %ecx, %ecx             # j = 0

.Lp2_sinner:
    cmpq %rbx, %rcx              # j >= n?
    jae .Lp2_sstore
    vmovsd (%rsi), %xmm1                    # A[j][i]
    vmulsd (%r15,%rcx,8), %xmm1, %xmm1      # * y_2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    leaq   (%rsi,%rbx,8), %rsi   # col_base += n*8
    incq   %rcx
    jmp .Lp2_sinner

.Lp2_sstore:
    vmovsd %xmm0, (%r13,%rdi,8)
    incq %rdi
    jmp .Lp2_scalar_tail

.Lp2_done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mvt, .-mvt
