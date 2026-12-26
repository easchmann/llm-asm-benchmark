# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# s = A^T r   (length m)
# q = A p     (length n)
#
# args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: r (8th arg)

    .globl bicg
    .text
    .p2align 4
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # save args into stable registers
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # s
    movq    %r8,  %rbx        # q
    movq    %r9,  %rbp        # p
    movq    16(%rsp), %r10    # r  (return addr + 6 pushed regs = 8 slots -> offset 48)
    # Note: compute correct offset below instead of hardcoding wrong value.

    # Recompute stack offset for 7th argument 'r':
    # After 6 pushes (48 bytes) + return address (8 bytes) = 56 bytes offset from rsp
    movq    56(%rsp), %r10    # r

    # ---- zero s[0..m-1] ----
    xorl    %eax, %eax
    testq   %r12, %r12
    jz      .Lskip_zero_s
.Lzero_s_loop:
    movq    %rax, %rcx
    cmpq    %r12, %rcx
    jge     .Lskip_zero_s
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rax
    jmp     .Lzero_s_loop
.Lskip_zero_s:

    # outer loop over i in [0, n)
    xorq    %r11, %r11        # i = 0
    testq   %r13, %r13
    jz      .Ldone

.Louter:
    cmpq    %r13, %r11
    jge     .Ldone

    # row pointer: A + i*m*8
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r9   # r9 = row pointer (A + i*m)

    # load r[i] into scalar and broadcast
    vmovsd  (%r10,%r11,8), %xmm1
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = broadcast r[i]

    # accumulator for q[i] = sum_j A[i,j]*p[j]
    vxorpd  %ymm2, %ymm2, %ymm2   # qacc (vector)
    vxorpd  %xmm3, %xmm3, %xmm3   # qacc scalar tail

    xorq    %rcx, %rcx            # j = 0
    movq    %r12, %rdx
    andq    $-4, %rdx             # m rounded down to multiple of 4

.Linner_vec:
    cmpq    %rdx, %rcx
    jge     .Linner_tail

    vmovupd (%r9,%rcx,8), %ymm4        # A[i, j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm5       # p[j..j+3]

    # q accumulation: qacc += A*p
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # s accumulation: s[j..j+3] += A[i,j..j+3] * r[i]
    vmulpd  %ymm4, %ymm1, %ymm7
    vmovupd (%r15,%rcx,8), %ymm8
    vaddpd  %ymm8, %ymm7, %ymm8
    vmovupd %ymm8, (%r15,%rcx,8)

    addq    $4, %rcx
    jmp     .Linner_vec

.Linner_tail:
    cmpq    %r12, %rcx
    jge     .Lreduce_q

    vmovsd  (%r9,%rcx,8), %xmm4
    vmovsd  (%rbp,%rcx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    vmulsd  %xmm1, %xmm4, %xmm7
    vmovsd  (%r15,%rcx,8), %xmm8
    vaddsd  %xmm8, %xmm7, %xmm8
    vmovsd  %xmm8, (%r15,%rcx,8)

    incq    %rcx
    jmp     .Linner_tail

.Lreduce_q:
    # horizontal sum of ymm2 (4 doubles) plus xmm3 scalar tail
    vextractf128 $1, %ymm2, %xmm9
    vaddpd  %xmm9, %xmm2, %xmm2      # xmm2 = [a0+a2, a1+a3]
    vhaddpd %xmm2, %xmm2, %xmm2      # xmm2[0] = sum of 4
    vaddsd  %xmm3, %xmm2, %xmm2      # add tail

    vmovsd  %xmm2, (%rbx,%r11,8)

    incq    %r11
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
