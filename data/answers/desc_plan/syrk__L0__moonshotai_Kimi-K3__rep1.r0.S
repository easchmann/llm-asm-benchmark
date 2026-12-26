# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64:
#   rdi  = n
#   rsi  = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx  = C  (n x n, row-major, only lower triangle j <= i is updated)
#   rcx  = A  (n x m, row-major)
#
# Strategy: for each (i, j<=i), compute with unit-stride vector loops
#   s = sum_{k=0..m-1} alpha * A[i*m+k] * A[j*m+k]
#   C[i*n+j] = beta * C[i*n+j] + s
# Since every lower-triangle element is beta-scaled before accumulation
# touches it in the source, and each output element is independent, this
# reordering is legal (modulo floating-point reassociation).

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rdi,8), %r8         # r8  = 8*n  (C row stride, bytes)
    leaq    0(,%rsi,8), %r9         # r9  = 8*m  (A row stride, bytes)
    leaq    -128(%r9), %rax         # rax = 8*m - 128  (phase A offset limit)
    leaq    -32(%r9), %r11          # r11 = 8*m - 32   (phase B offset limit)

    vbroadcastsd %xmm0, %ymm0       # ymm0 = (alpha, alpha, alpha, alpha)

    movq    %rdx, %rbx              # rbx -> C row i
    movq    %rcx, %r12              # r12 -> A row i
    xorl    %r14d, %r14d            # r14 = i = 0

.Li_head:
    cmpq    %rdi, %r14
    jge     .Ldone

    movq    %rcx, %r13              # r13 -> A row j
    xorl    %r15d, %r15d            # r15 = j = 0

.Lj_head:
    cmpq    %r14, %r15
    jg      .Li_next                # exit when j > i (implement j <= i)

    # accumulators for s
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %xmm8, %xmm8, %xmm8
    xorl    %r10d, %r10d            # r10 = k byte offset = 0

    # ---- Phase A: 16 doubles (128 bytes) per iteration ----
.LpA_head:
    cmpq    %rax, %r10
    jg      .LpB_head

    vmovupd  0(%r12,%r10), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6     # alpha * A_i[k..k+3]
    vmovupd  0(%r13,%r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7     # * A_j[k..k+3]
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd 32(%r12,%r10), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd 32(%r13,%r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 64(%r12,%r10), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd 64(%r13,%r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd 96(%r12,%r10), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd 96(%r13,%r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $128, %r10
    jmp     .LpA_head

    # ---- Phase B: 4 doubles (32 bytes) per iteration ----
.LpB_head:
    cmpq    %r11, %r10
    jg      .LpC_head

    vmovupd  0(%r12,%r10), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd  0(%r13,%r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    addq    $32, %r10
    jmp     .LpB_head

    # ---- Phase C: scalar tail (0..3 doubles left) ----
.LpC_head:
    cmpq    %r9, %r10
    jge     .Lreduce

    vmovsd  0(%r12,%r10), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6     # alpha * A_i[k]
    vmovsd  0(%r13,%r10), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7     # * A_j[k]
    vaddsd  %xmm7, %xmm8, %xmm8

    addq    $8, %r10
    jmp     .LpC_head

    # ---- horizontal reduction: ymm2+ymm3+ymm4+ymm5+xmm8 -> low lane of xmm2 ----
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm2, %xmm2     # xmm2 low = s

    # C[i*n+j] = beta * C[i*n+j] + s
    vmovsd  (%rbx,%r15,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r15,8)

    addq    %r9, %r13               # advance A row j
    addq    $1, %r15                # j++
    jmp     .Lj_head

.Li_next:
    addq    %r9, %r12               # advance A row i
    addq    %r8, %rbx               # advance C row i
    addq    $1, %r14                # i++
    jmp     .Li_head

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
