    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10          # r pointer

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # ---------------- zero s[0..m-1] ----------------
    vpxor   %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rdi, %r11
    andq    $-4, %r11               # m4 = m & ~3
    je      .Lzs_tail
.Lzs_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzs_loop
.Lzs_tail:
    cmpq    %rdi, %rax
    jae     .Lzs_done
.Lzs_t1:
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lzs_t1
.Lzs_done:

    # r11 holds m & ~3  (vector trip count for inner loops)
    # r12 = A row pointer
    movq    %rdx, %r12
    xorq    %r13, %r13              # i = 0

    # rbx = m*8 (row byte stride)
    movq    %rdi, %rbx
    shlq    $3, %rbx

.Lrow_loop:
    vbroadcastsd (%r10,%r13,8), %ymm3     # ymm3 = r[i] (4x)
    vxorpd  %ymm2, %ymm2, %ymm2           # q accumulator vector
    vxorpd  %xmm4, %xmm4, %xmm4           # q accumulator scalar

    xorq    %rax, %rax                    # j = 0
    cmpq    $0, %r11
    je      .Linner_tail

    # unroll by 8 where possible
    movq    %rdi, %r14
    andq    $-8, %r14                     # m8 = m & ~7
    je      .Linner_v4

.Linner_v8:
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd 32(%r12,%rax,8), %ymm5

    vmovupd (%rcx,%rax,8), %ymm1
    vmovupd 32(%rcx,%rax,8), %ymm6
    vfmadd231pd %ymm3, %ymm0, %ymm1
    vfmadd231pd %ymm3, %ymm5, %ymm6
    vmovupd %ymm1, (%rcx,%rax,8)
    vmovupd %ymm6, 32(%rcx,%rax,8)

    vmovupd (%r9,%rax,8), %ymm7
    vmovupd 32(%r9,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm0, %ymm2
    vfmadd231pd %ymm8, %ymm5, %ymm2

    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Linner_v8

.Linner_v4:
    cmpq    %r11, %rax
    jae     .Linner_tail
.Linner_v4_loop:
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%rcx,%rax,8), %ymm1
    vfmadd231pd %ymm3, %ymm0, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)
    vmovupd (%r9,%rax,8), %ymm7
    vfmadd231pd %ymm7, %ymm0, %ymm2
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Linner_v4_loop

.Linner_tail:
    cmpq    %rdi, %rax
    jae     .Linner_reduce
.Linner_tail_loop:
    vmovsd  (%r12,%rax,8), %xmm0           # A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm1           # s[j]
    vfmadd231sd %xmm3, %xmm0, %xmm1        # s[j] += r[i]*A
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmovsd  (%r9,%rax,8), %xmm7            # p[j]
    vfmadd231sd %xmm7, %xmm0, %xmm4        # qs += A*p
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Linner_tail_loop

.Linner_reduce:
    # horizontal sum of ymm2 + xmm4 -> q[i]
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm0            # [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r13,8)

    addq    %rbx, %r12                     # A += m
    addq    $1, %r13
    cmpq    %rsi, %r13
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
