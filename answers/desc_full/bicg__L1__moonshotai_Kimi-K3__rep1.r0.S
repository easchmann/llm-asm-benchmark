    .text
    .p2align 4
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r = [rsp+8]
#
# Semantics:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#       q[i]  = sum_j A[i*m+j] * p[j]
#       s[j] += r[i] * A[i*m+j]        for all j

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    40(%rsp), %r10          # r (7th argument on the stack)

    vxorpd  %ymm0, %ymm0, %ymm0

    # ------------------------- s[0..m-1] = 0 -------------------------
    movq    %rdi, %r13
    shrq    $2, %r13                # number of full 4-double blocks
    movq    %rcx, %rax              # walking pointer over s
    testq   %r13, %r13
    je      .Lz_tail
    .p2align 4
.Lz_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r13
    jne     .Lz_vec
.Lz_tail:
    movq    %rdi, %r13
    andq    $3, %r13                # leftover columns (m & 3)
    je      .Lz_done
.Lz_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r13
    jne     .Lz_scalar
.Lz_done:

    # ------------------------- loop over rows -------------------------
    xorq    %r11, %r11              # i = 0
    .p2align 4
.Lrow_loop:
    cmpq    %rsi, %r11
    jge     .Ldone

    # rax = &A[i*m]
    movq    %r11, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %rax

    vbroadcastsd (%r10,%r11,8), %ymm3   # all lanes = r[i]

    # q accumulators (multiple to break the add dependency chain)
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10

    movq    %rcx, %rbx              # &s[j]
    movq    %r9,  %r12              # &p[j]

    # ---- 16 columns per iteration ----
    movq    %rdi, %r13
    shrq    $4, %r13                # m / 16
    je      .Lcols4
    .p2align 4
.Lcol16:
    vmovupd   (%rax), %ymm4         # A[i][j..j+3]
    vmovupd   (%r12), %ymm5         # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5     # A*p
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm4, %ymm4     # r[i]*A
    vmovupd   (%rbx), %ymm6         # s[j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6,   (%rbx)

    vmovupd 32(%rax), %ymm4
    vmovupd 32(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm8, %ymm8
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd 32(%rbx), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, 32(%rbx)

    vmovupd 64(%rax), %ymm4
    vmovupd 64(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm9, %ymm9
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd 64(%rbx), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, 64(%rbx)

    vmovupd 96(%rax), %ymm4
    vmovupd 96(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm10, %ymm10
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd 96(%rbx), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, 96(%rbx)

    addq    $128, %rax
    addq    $128, %rbx
    addq    $128, %r12
    decq    %r13
    jne     .Lcol16

    # ---- 4 columns per iteration for (m & 15) / 4 blocks ----
.Lcols4:
    movq    %rdi, %r14
    shrq    $2, %r14
    andq    $3, %r14                # remaining full 4-double blocks
    je      .Ltail_setup
    .p2align 4
.Lcol4:
    vmovupd (%rax), %ymm4
    vmovupd (%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rbx), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx)
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %r12
    decq    %r14
    jne     .Lcol4

    # ---- scalar tail: m & 3 columns ----
.Ltail_setup:
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar q accumulator
    movq    %rdi, %r14
    andq    $3, %r14
    je      .Lrow_finish
.Lcol1:
    vmovsd  (%rax), %xmm4           # A[i][j]
    vmovsd  (%r12), %xmm5           # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6     # qacc += A*p
    vmovsd  (%rbx), %xmm7           # s[j]
    vmulsd  %xmm3, %xmm4, %xmm4     # r[i]*A (low lane of ymm3)
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%rbx)
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r14
    jne     .Lcol1

    # ---- reduce accumulators and store q[i] ----
.Lrow_finish:
    vaddpd  %ymm8,  %ymm2, %ymm2
    vaddpd  %ymm9,  %ymm2, %ymm2
    vaddpd  %ymm10, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2     # add scalar tail contribution
    vmovsd  %xmm2, (%r8,%r11,8)     # q[i]

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
