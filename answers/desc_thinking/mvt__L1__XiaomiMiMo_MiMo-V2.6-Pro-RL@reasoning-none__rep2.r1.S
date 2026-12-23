    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # r8  = y_2 (kept)
    movq    %r9, %rbx           # rbx = A

    testq   %r12, %r12
    jle     .Ldone

    # ---------------------------------------------------------------
    # Part 1: x1[i] += sum_j A[i][j] * y_1[j]
    # ---------------------------------------------------------------
    xorq    %rax, %rax          # i = 0
.Lrow_loop:
    cmpq    %r12, %rax
    jge     .Lrow_loop_end

    # rdi = &A[i][0] = A + i*n*8
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rbx, %rcx, 8), %rdi

    # ymm0 = vector accumulator (4 lanes), ymm1 lane 0 = tail accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rcx, %rcx          # j = 0
    movq    %r12, %rsi          # limit = n
.Lcol_loop:
    movq    %rsi, %rdx
    subq    %rcx, %rdx          # rdx = n - j
    cmpq    $4, %rdx
    jl      .Lcol_scalar

    vmovupd (%rdi, %rcx, 8), %ymm2
    vmovupd (%r15, %rcx, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lcol_loop

.Lcol_scalar:
    cmpq    %rcx, %rsi
    jle     .Lcol_done

    vmovsd  (%rdi, %rcx, 8), %xmm4
    vmulsd  (%r15, %rcx, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $1, %rcx
    jmp     .Lcol_loop

.Lcol_done:
    # Horizontal sum of ymm0 into xmm0 low
    vextractf128 $1, %ymm0, %xmm2       # xmm2 = [a2, a3]
    vaddpd  %xmm2, %xmm0, %xmm0         # xmm0 = [a0+a2, a1+a3]
    vmovhlps %xmm0, %xmm0, %xmm2        # xmm2 low = a1+a3
    vaddsd  %xmm2, %xmm0, %xmm0         # xmm0 low = a0+a1+a2+a3

    # Add tail accumulator (from ymm1 lane 0)
    vaddsd  %xmm1, %xmm0, %xmm0

    # x1[i] += sum
    vaddsd  (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)

    addq    $1, %rax
    jmp     .Lrow_loop

.Lrow_loop_end:

    # ---------------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j][i] * y_2[j]
    # A[j][i] is at A + (j*n + i)*8: strided access. Accumulate scalar with
    # 2 wide-serial accumulators for latency hiding via separate registers.
    # ---------------------------------------------------------------
    xorq    %rax, %rax
.Lcol_outer:
    cmpq    %r12, %rax
    jge     .Ldone

    # rdi picks up A[0][i] = A + i*8; stride = n*8
    leaq    (%rbx, %rax, 8), %rdi

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2

    xorq    %rcx, %rcx
    movq    %r12, %rdx
.Lrow_inner:
    cmpq    %rcx, %rdx
    jle     .Lrow_inner_end

    vmovsd  (%rdi), %xmm1                   # A[j][i]
    vmulsd  (%r8, %rcx, 8), %xmm1, %xmm1    # * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0

    leaq    (%rdi, %r12, 8), %rdi            # next row at same column
    addq    $1, %rcx
    jmp     .Lrow_inner

.Lrow_inner_end:
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)

    addq    $1, %rax
    jmp     .Lcol_outer

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
