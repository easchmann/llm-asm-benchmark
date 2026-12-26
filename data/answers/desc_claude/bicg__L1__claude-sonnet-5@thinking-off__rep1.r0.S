# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [stack] = r
#
# SysV x86-64 calling convention.

    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load r pointer from stack (7th argument)
    movq    16(%rsp), %r10          # r10 = r (pointer)

    # Save args into stable registers
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %rbx              # rbx = n  (need to save rbx)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbp              # rbp = m
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = A
    movq    %rcx, %r14              # r14 = s
    movq    %r8,  %r15              # r15 = q
    movq    %r9,  %rbx              # rbx = p
    # r10 already holds r

    testq   %rbp, %rbp
    jle     .Ldone

    # Zero s[0..m-1]
    xorq    %rax, %rax
.Lzero_loop:
    movq    $0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbp, %rax
    jl      .Lzero_loop

    testq   %r12, %r12
    jle     .Ldone

    xorq    %r8, %r8                # r8 = i (row index)
.Lrow_loop:
    # Compute q[i] = sum_j A[i][j]*p[j]
    movq    %r8, %rax
    imulq   %rbp, %rax              # rax = i*m
    leaq    (%r13,%rax,8), %r9      # r9 = &A[i*m]  (row pointer)

    # broadcast r[i] into xmm1 for later use (scalar) and ymm for vector
    vmovsd  (%r10,%r8,8), %xmm1
    vbroadcastsd (%r10,%r8,8), %ymm2   # ymm2 = r[i] broadcast

    xorq    %rcx, %rcx              # rcx = j
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator for q[i]

    movq    %rbp, %rdx
    andq    $-4, %rdx               # rdx = m rounded down to multiple of 4

.Lcol_vec_loop:
    cmpq    %rdx, %rcx
    jge     .Lcol_vec_done

    # load A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3
    # q accumulation: ymm0 += ymm3 * p[j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm0

    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmovupd (%r14,%rcx,8), %ymm5
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%r14,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol_vec_loop

.Lcol_vec_done:
    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum of 4 lanes

.Lcol_scalar_loop:
    cmpq    %rbp, %rcx
    jge     .Lcol_scalar_done

    vmovsd  (%r9,%rcx,8), %xmm3      # A[i][j]
    vmovsd  (%rbx,%rcx,8), %xmm4     # p[j]
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0      # accumulate into q sum

    vmovsd  (%r14,%rcx,8), %xmm6     # s[j]
    vmulsd  %xmm1, %xmm3, %xmm7      # r[i]*A[i][j]
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%rcx,8)

    incq    %rcx
    jmp     .Lcol_scalar_loop

.Lcol_scalar_done:
    vmovsd  %xmm0, (%r15,%r8,8)      # q[i] = sum

    vzeroupper
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size bicg, .-bicg
