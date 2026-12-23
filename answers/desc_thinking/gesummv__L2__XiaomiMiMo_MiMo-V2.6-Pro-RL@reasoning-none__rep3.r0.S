    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # A
    movq    %rdx, %r13      # B
    movq    %rcx, %r15      # tmp
    movq    %r8,  %r14      # x
    movq    %r9,  %r10      # y

    # Broadcast scalars
    vmovddup %xmm0, %xmm12
    vmovddup %xmm1, %xmm13

    xorq    %rdi, %rdi          # i = 0

.row_loop:
    cmpq    %rbx, %rdi
    jge     .done

    # Row index base: rax = i*n
    movq    %rdi, %rax
    imulq   %rbx, %rax

    leaq    (%r12, %rax, 8), %rsi   # Arow
    leaq    (%r13, %rax, 8), %rdx   # Brow

    # Vectorized reduction over columns
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9

    movq    %rbx, %r8
    shrq    $2, %r8                 # n / 4
    xorq    %rcx, %rcx              # j offset (bytes * 8)

.vec_loop:
    testq   %r8, %r8
    jz      .vec_done

    vmovupd (%rsi, %rcx), %ymm0
    vmovupd (%rdx, %rcx), %ymm1
    vmovupd (%r14, %rcx), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm9, %ymm9

    addq    $32, %rcx
    decq    %r8
    jnz     .vec_loop

.vec_done:
    # Horizontal sum of ymm8, ymm9
    vhaddpd %ymm8, %ymm8, %ymm8    # [a0+a1, a0+a1, a2+a3, a2+a3]
    vextractf128 $1, %ymm8, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8   # dotA

    vhaddpd %ymm9, %ymm9, %ymm9
    vextractf128 $1, %ymm9, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9   # dotB

    # Scalar tail: j starts at (n & ~3)
    movq    %rbx, %rax
    andq    $-4, %rax
    movq    %rbx, %r8
    subq    %rax, %r8           # tail count
    testq   %r8, %r8
    jz      .t

    movq    %rax, %rcx
    shlq    $3, %rcx            # byte offset for tail start

.scalar_loop:
    vmovsd  (%rsi, %rcx), %xmm0
    vmulsd  (%r14, %rcx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

    vmovsd  (%rdx, %rcx), %xmm0
    vmulsd  (%r14, %rcx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm9, %xmm9

    addq    $8, %rcx
    decq    %r8
    jnz     .scalar_loop

.t:
    # tmp[i] = dotA
    vmovsd  %xmm8, (%r15, %rdi, 8)

    # y[i] = alpha*dotA + beta*dotB
    # Use AVX2: broadcast-ish via standard SSE ops
    vmulsd  %xmm12, %xmm8, %xmm5
    vmulsd  %xmm13, %xmm9, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10, %rdi, 8)

    incq    %rdi
    jmp     .row_loop

.done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
