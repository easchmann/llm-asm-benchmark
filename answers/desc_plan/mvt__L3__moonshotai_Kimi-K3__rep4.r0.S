# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
#
# One row-major sweep over A computes both:
#   x1[i] += sum_j A[i*n+j] * y_1[j]
#   x2[j] += A[i*n+j] * y_2[i]        (rank-one update per row)

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx                    # rbx  = row index i
    pushq   %r12                    # r12  = &A[i*n]   (row base)
    pushq   %r13                    # r13  = &x1[i]
    pushq   %r14                    # r14  = &y_2[i]
    pushq   %r15                    # r15  = current y_1 pointer

    movq    %rdi, %r10
    salq    $3, %r10                # r10  = 8*n (row stride in bytes)
    movq    %rdi, %r11
    shrq    $2, %r11                # r11  = n/4 (full 4-double vectors per row)

    xorl    %ebx, %ebx              # i = 0
    movq    %r9,  %r12              # row base = A
    movq    %rsi, %r13              # &x1[0]
    movq    %r8,  %r14              # &y_2[0]

    testq   %rdi, %rdi
    jle     .Ldone                  # also handles n == 0

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 partial sums for the x1 dot product
    vbroadcastsd (%r14), %ymm3      # y_2[i] in all four lanes

    movq    %r12, %rax              # rax = current A element
    movq    %rcx, %r15              # r15 = current y_1 element
    movq    %rdx, %rsi              # rsi = current x2 element
    movq    %r11, %r8               # r8  = vector-loop counter
    testq   %r8, %r8
    je      .Lreduce

.Lvec_loop:                         # process j .. j+3
    vmovupd (%rax), %ymm1           # A[i*n+j..j+3]
    vmovupd (%r15), %ymm2           # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # x1 partial sums

    vmulpd  %ymm3, %ymm1, %ymm1     # A[..] * y_2[i]
    vmovupd (%rsi), %ymm2           # x2[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)           # x2[j..j+3] updated

    addq    $32, %rax
    addq    $32, %r15
    addq    $32, %rsi
    decq    %r8
    jne     .Lvec_loop

.Lreduce:                           # horizontal sum of ymm0 -> xmm0 low lane
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    movq    %rdi, %r8               # tail count = n mod 4
    andq    $3, %r8
    je      .Lfinish_row

.Ltail_loop:                        # process one remaining element
    vmovsd  (%rax), %xmm1           # A[i*n+j]
    vmovsd  (%r15), %xmm2           # y_1[j]
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # x1 dot product

    vmulsd  %xmm3, %xmm1, %xmm1     # A[..] * y_2[i] (low lane)
    vmovsd  (%rsi), %xmm2           # x2[j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)           # x2[j] updated

    addq    $8, %rax
    addq    $8, %r15
    addq    $8, %rsi
    decq    %r8
    jne     .Ltail_loop

.Lfinish_row:
    vmovsd  (%r13), %xmm1           # old x1[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)           # x1[i] += row dot product

    addq    %r10, %r12              # next A row
    addq    $8,   %r13              # next x1 element
    addq    $8,   %r14              # next y_2 element
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
