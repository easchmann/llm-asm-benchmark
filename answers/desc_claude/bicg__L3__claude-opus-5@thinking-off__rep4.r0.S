    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 16(%rbp) = r
#
# A is n x m row-major.  s[j] = sum_i A[i][j]*r[i]   (m elements)
#                        q[i] = sum_j A[i][j]*p[j]   (n elements)
#
# Single pass over A: zero s first, then for each row i add r[i]*A[i][:]
# into s while accumulating the dot product A[i][:] . p into q[i].

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15          # r pointer

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # ---------------- zero s[0..m-1] ----------------
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %r10
    andq    $-4, %r10               # m & ~3
    je      .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lzero_loop
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Lzero_end
.Lzero_tail_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero_tail_loop
.Lzero_end:

    # ---------------- main loop over rows ----------------
    movq    %rdx, %r11              # row pointer = A + i*m
    xorq    %r12, %r12              # i = 0
    movq    %rdi, %r13
    andq    $-4, %r13               # m4 = m & ~3
    leaq    (,%rdi,8), %r14         # row stride in bytes = m*8

.Lrow_loop:
    vbroadcastsd (%r15,%r12,8), %ymm3   # r[i] in all 4 lanes
    vxorpd  %ymm2, %ymm2, %ymm2         # q[i] accumulator
    xorq    %rax, %rax                  # j = 0

    testq   %r13, %r13
    je      .Lrow_hsum

.Lvec_loop:
    vmovupd (%r11,%rax,8), %ymm0        # a = A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm1        # s[j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm4         # a * r[i]
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm0, %ymm5  # a * p[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .Lvec_loop

.Lrow_hsum:
    # horizontal sum of ymm2 into low double of xmm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    cmpq    %rdi, %rax
    jae     .Lrow_store

.Lscalar_loop:
    vmovsd  (%r11,%rax,8), %xmm0        # a = A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm1        # s[j]
    vmulsd  %xmm3, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm0, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm2, (%r8,%r12,8)         # q[i]
    addq    %r14, %r11                  # advance to next row
    incq    %r12
    cmpq    %rsi, %r12
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
