    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s,
#           double *q, const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # return address + 6 saved regs = 56 bytes above original rsp-8 ...
    # stack arg 'r' was at 8(%rsp) on entry -> now at 8+48 = 56(%rsp)
    movq    56(%rsp), %r15         # r15 = r

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %rbx             # rbx = m
    movq    %rsi, %rbp             # rbp = n

    # ---------------- s[0..m-1] = 0.0 ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rbx, %r11
    andq    $-4, %r11
    je      .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzero_loop
.Lzero_tail:
    cmpq    %rbx, %rax
    jae     .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lzero_tail_loop
.Lzero_done:

    # r12 = m & -8 : vector body limit (8 doubles per iteration)
    movq    %rbx, %r12
    andq    $-8, %r12
    # r13 = m & -4 : limit for 4-wide cleanup
    movq    %rbx, %r13
    andq    $-4, %r13

    xorq    %r14, %r14             # r14 = i = 0
    # rdx walks the row base pointer of A

.Lrow_loop:
    vbroadcastsd (%r15,%r14,8), %ymm7    # ymm7 = r[i] (broadcast)
    vxorpd  %ymm4, %ymm4, %ymm4          # q accumulator 0
    vxorpd  %ymm5, %ymm5, %ymm5          # q accumulator 1
    xorq    %rax, %rax                   # j = 0

    testq   %r12, %r12
    je      .Lv4_check

.Lv8_loop:
    vmovupd (%rdx,%rax,8), %ymm0         # A[i][j..j+3]
    vmovupd 32(%rdx,%rax,8), %ymm1       # A[i][j+4..j+7]

    # s[j..] += r[i] * A[i][j..]
    vmovupd (%rcx,%rax,8), %ymm2
    vmovupd 32(%rcx,%rax,8), %ymm3
    vmulpd  %ymm7, %ymm0, %ymm8
    vmulpd  %ymm7, %ymm1, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    vmovupd %ymm2, (%rcx,%rax,8)
    vmovupd %ymm3, 32(%rcx,%rax,8)

    # q[i] += A[i][j..] * p[j..]
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5

    addq    $8, %rax
    cmpq    %r12, %rax
    jb      .Lv8_loop

.Lv4_check:
    cmpq    %r13, %rax
    jae     .Lhsum

.Lv4_loop:
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm7, %ymm0, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)

    vmovupd (%r9,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .Lv4_loop

.Lhsum:
    # horizontal sum of ymm4 + ymm5 -> xmm6 (scalar)
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm6          # xmm6 = partial q[i]

    # scalar tail for remaining j
    cmpq    %rbx, %rax
    jae     .Lstore_q

.Lscalar_loop:
    vmovsd  (%rdx,%rax,8), %xmm0         # A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm1         # s[j]
    vmulsd  %xmm7, %xmm0, %xmm2          # xmm7 low lane = r[i]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)

    vmulsd  (%r9,%rax,8), %xmm0, %xmm0   # A[i][j]*p[j]
    vaddsd  %xmm0, %xmm6, %xmm6

    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lscalar_loop

.Lstore_q:
    vmovsd  %xmm6, (%r8,%r14,8)          # q[i]

    leaq    (%rdx,%rbx,8), %rdx          # advance A to next row
    incq    %r14
    cmpq    %rbp, %r14
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
