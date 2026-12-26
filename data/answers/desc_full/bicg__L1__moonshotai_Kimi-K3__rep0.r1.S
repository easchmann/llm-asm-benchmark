    .text
    .p2align 4
    .globl bicg
    .type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
bicg:
    movq    8(%rsp), %r10           # r

    pushq   %rbx
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r14              # current row pointer of A
    movq    %rdi, %rbx
    shlq    $3, %rbx                # row stride in bytes
    movq    %rdi, %r11
    andq    $-4, %r11               # columns handled by 4-wide vectors
    xorq    %r15, %r15              # i = 0

    # ---- s[j] = 0 for j in [0, m) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              # j = 0
.Lzero_s:
    cmpq    %r11, %rax
    jae     .Lzero_s_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_s
.Lzero_s_tail:
    cmpq    %rdi, %rax
    jae     .Lrows
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lzero_s_tail

    # ---- for each row i of A ----
.Lrows:
    cmpq    %rsi, %r15
    jae     .Ldone

    vbroadcastsd (%r10,%r15,8), %ymm3
    vxorpd  %ymm1, %ymm1, %ymm1     # q accumulator
    xorq    %rax, %rax              # j = 0

.Lrow_vec:
    cmpq    %r11, %rax
    jae     .Lrow_reduce

    vmovupd (%r14,%rax,8), %ymm2    # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm4     # p[j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm4     # A*p
    vaddpd  %ymm4, %ymm1, %ymm1     # qacc += A*p

    vmulpd  %ymm2, %ymm3, %ymm5     # r[i] * A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm6    # s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vec

.Lrow_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     # q[i] so far in low lane of xmm1

.Lrow_tail:
    cmpq    %rdi, %rax
    jae     .Lstore_q

    vmovsd  (%r14,%rax,8), %xmm2    # A[i][j]
    vmovsd  (%r9,%rax,8), %xmm4     # p[j]
    vmulsd  %xmm4, %xmm2, %xmm4     # A[i][j] * p[j]
    vaddsd  %xmm4, %xmm1, %xmm1

    vmulsd  %xmm2, %xmm3, %xmm5     # r[i] * A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm6    # s[j]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)

    addq    $1, %rax
    jmp     .Lrow_tail

.Lstore_q:
    vmovsd  %xmm1, (%r8,%r15,8)     # q[i]
    addq    %rbx, %r14              # next row of A
    addq    $1, %r15
    jmp     .Lrows

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
