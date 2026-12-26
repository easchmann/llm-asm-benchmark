#
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   x1[i] += sum_j A[i*n+j] * y_1[j]
#   x2[j] += sum_i A[i*n+j] * y_2[i]
#
# One pass over the rows of A:
#   for i = 0 .. n-1:
#       x1[i] += dot( A[i], y_1 )
#       x2    += y_2[i] * A[i]
#
# Registers:
#   r13 = n            r8  = x1 walk        r15 = y_2 base
#   rbx = x2 base      r14 = y_1 base       r12 = A base
#
        .text
        .globl  mvt
        .type   mvt, @function

mvt:                                    # rdi=n rsi=x1 rdx=x2 rcx=y_1 r8=y_2 r9=A
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %r8,  %r15              # r15 = y_2 base (save BEFORE r8 is reused!)
        movq    %rdi, %r13              # r13 = n
        movq    %rsi, %r8               # r8  = x1 walk
        movq    %rdx, %rbx              # rbx = x2 base
        movq    %rcx, %r14              # r14 = y_1 base
        movq    %r9,  %r12              # r12 = A base

        testq   %r13, %r13
        jle     .Ldone

        movq    %r12, %r9               # r9 = A row base (walks)
        movq    %r15, %rdx              # rdx = y_2 walk
        movq    %r13, %rdi              # rdi = rows remaining

.Lrow:
        vxorpd  %ymm8,   %ymm8,   %ymm8         # dot accumulators
        vxorpd  %ymm9,   %ymm9,   %ymm9
        vxorpd  %xmm12,  %xmm12,  %xmm12        # scalar tail accumulator

        vbroadcastsd (%rdx), %ymm7              # ymm7 = y_2[i]

        movq    %r13, %rax                      # columns remaining
        movq    %r14, %rcx                      # y_1 walk
        movq    %r9,  %r10                      # A row walk
        movq    %rbx, %rsi                      # x2 walk

        cmpq    $8, %rax
        jb      .L4

# ---- 8 doubles per iteration ----
.L8:
        vmovupd (%r10),   %ymm0                 # A[i][k .. k+3]
        vmovupd 32(%r10), %ymm2                 # A[i][k+4 .. k+7]
        vmovupd (%rcx),   %ymm3                 # y_1[k .. k+3]
        vmovupd 32(%rcx), %ymm4                 # y_1[k+4 .. k+7]
        vmovupd (%rsi),   %ymm5                 # x2[k .. k+3]
        vmovupd 32(%rsi), %ymm6                 # x2[k+4 .. k+7]

        vmulpd  %ymm3, %ymm0, %ymm3             # A * y_1
        vmulpd  %ymm4, %ymm2, %ymm4
        vaddpd  %ymm3, %ymm8,  %ymm8            # accumulate dot
        vaddpd  %ymm4, %ymm9,  %ymm9

        vmulpd  %ymm7, %ymm0, %ymm0             # A * y_2[i]
        vmulpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm0, %ymm0             # x2 += A * y_2[i]
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm2, 32(%rsi)

        addq    $64, %r10
        addq    $64, %rcx
        addq    $64, %rsi
        subq    $8,  %rax
        cmpq    $8,  %rax
        jae     .L8

# ---- 4 doubles per iteration ----
.L4:
        cmpq    $4, %rax
        jb      .L1
.L4l:
        vmovupd (%r10), %ymm0
        vmovupd (%rcx), %ymm3
        vmovupd (%rsi), %ymm5

        vmulpd  %ymm3, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8

        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)

        addq    $32, %r10
        addq    $32, %rcx
        addq    $32, %rsi
        subq    $4,  %rax
        cmpq    $4,  %rax
        jae     .L4l

# ---- scalar tail (0..3 elements) ----
.L1:
        testq   %rax, %rax
        jz      .Lreduce
.L1l:
        vmovsd  (%r10), %xmm0
        vmulsd  (%rcx), %xmm0, %xmm3             # A * y_1
        vaddsd  %xmm3,  %xmm12, %xmm12

        vmulsd  %xmm7,  %xmm0, %xmm0             # A * y_2[i]
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0,  (%rsi)

        addq    $8, %r10
        addq    $8, %rcx
        addq    $8, %rsi
        decq    %rax
        jnz     .L1l

# ---- horizontal sum, store x1[i] ----
.Lreduce:
        vaddpd  %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm10
        vaddpd  %xmm10, %xmm8, %xmm8             # [a0+a2, a1+a3]
        vunpckhpd %xmm8, %xmm8, %xmm9            # [a1+a3, a1+a3]
        vaddsd  %xmm9,  %xmm8, %xmm8             # a0+a2+a1+a3
        vaddsd  %xmm12, %xmm8, %xmm8             # + scalar tail

        vaddsd  (%r8), %xmm8, %xmm8              # x1[i] += dot
        vmovsd  %xmm8, (%r8)

        addq    $8, %r8                          # next x1 element
        addq    $8, %rdx                         # next y_2 element
        leaq    (%r9,%r13,8), %r9                # next row of A
        decq    %rdi
        jnz     .Lrow

        vzeroupper

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
