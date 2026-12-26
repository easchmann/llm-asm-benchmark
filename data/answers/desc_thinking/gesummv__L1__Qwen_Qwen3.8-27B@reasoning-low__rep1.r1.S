    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4

gesummv:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Parameters (System V ABI):
    # Integer/pointer: n->%rdi, A->%rsi, B->%rdx, tmp->%rcx, x->%r8, y->%r9
    # FP: alpha->%xmm0, beta->%xmm1

    movq    %rdi, %r12              # r12 = n
    vmovapd %xmm0, %xmm6            # xmm6 = alpha
    vmovapd %xmm1, %xmm7            # xmm7 = beta
    movq    %rsi, %r13              # r13 = A
    movq    %rdx, %r14              # r14 = B
    movq    %rcx, %r15              # r15 = tmp
    # r8 = x, r9 = y

    xorl    %r10d, %r10d            # r10 = row index i = 0

.Louter:
    # Row offset in bytes: i * n * 8
    movq    %r12, %rax
    imulq   %r10, %rax
    shlq    $3, %rax

    leaq    (%r13, %rax), %rcx      # rcx = &A[i*n]
    leaq    (%r14, %rax), %rdx      # rdx = &B[i*n]

    # Zero 256-bit accumulators
    vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = dot_A
    vpxor   %ymm1, %ymm1, %ymm1     # ymm1 = dot_B

    # Pointers for inner loop
    movq    %r8,  %rsi              # rsi = x

    # Vectorized inner loop: n/4 iterations
    movq    %r12, %rax
    shrq    $2, %rax

.Linner:
    vmovupd (%rcx), %ymm2           # A row chunk
    vmovupd (%rsi), %ymm3           # x chunk
    vmovupd (%rdx), %ymm4           # B row chunk

    vmulpd  %ymm3, %ymm2, %ymm2     # A*x
    vaddpd  %ymm2, %ymm0, %ymm0     # dot_A +=

    vmulpd  %ymm3, %ymm4, %ymm4     # B*x
    vaddpd  %ymm4, %ymm1, %ymm1     # dot_B +=

    addq    $32, %rcx
    addq    $32, %rsi
    addq    $32, %rdx

    decq    %rax
    jnz     .Linner

    # Scalar remainder: n % 4 elements
    movq    %r12, %rax
    andq    $3, %rax
    jz      .Lno_rem

    vxorpd  %xmm4, %xmm4, %xmm4     # rem_A = 0
    vxorpd  %xmm5, %xmm5, %xmm5     # rem_B = 0

.Lrem_iter:
    vmovsd  (%rcx), %xmm2
    vmulsd  (%rsi), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  (%rdx), %xmm3
    vmulsd  (%rsi), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    addq    $8, %rcx
    addq    $8, %rsi
    addq    $8, %rdx

    decq    %rax
    jnz     .Lrem_iter

.Lno_rem:
    # Horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [c, d]
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a, b]
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    vpshufd $0x01, %xmm0, %xmm2     # xmm2 = [b+d, a+c]
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [a+b+c+d, ...]
    vaddsd  %xmm4, %xmm0, %xmm0     # + rem_A = dot_A

    # Horizontal sum of ymm1 -> xmm1[0]
    vextractf128 $1, %ymm1, %xmm3   # xmm3 = [c, d]
    vextractf128 $0, %ymm1, %xmm1   # xmm1 = [a, b]
    vaddpd  %xmm3, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
    vpshufd $0x01, %xmm1, %xmm3     # xmm3 = [b+d, a+c]
    vaddpd  %xmm3, %xmm1, %xmm1     # xmm1 = [a+b+c+d, ...]
    vaddsd  %xmm5, %xmm1, %xmm1     # + rem_B = dot_B

    # Store tmp[i] = dot_A
    movq    %r10, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%r15, %rax)

    # y[i] = alpha * dot_A + beta * dot_B
    vmulsd  %xmm6, %xmm0, %xmm2
    vmulsd  %xmm7, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    # Store y[i]
    movq    %r10, %rax
    shlq    $3, %rax
    movsd   %xmm2, (%r9, %rax)

    # Next row
    incq    %r10
    cmpq    %r12, %r10
    jl      .Louter

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gesummv, .-gesummv
