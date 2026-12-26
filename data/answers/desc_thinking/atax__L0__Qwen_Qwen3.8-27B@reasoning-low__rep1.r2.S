    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # m
    movq    %rsi, %r12      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # x
    movq    %r8,  %r15      # y
    movq    %r9,  %rbp      # tmp

    # === Zero y (n doubles) ===
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r12, %rcx
    shrq    $2, %rcx        # rcx = n/4
    je      .Lzero_tail
    movq    %r15, %rdx
.Lzero_loop:
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm0, 32(%rdx)
    addq    $64, %rdx
    decq    %rcx
    jne     .Lzero_loop
.Lzero_tail:
    movq    %r12, %rcx
    andq    $3, %rcx        # rcx = n % 4
    je      .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jne     .Lzero_tail_loop
.Lzero_done:

    # === Outer loop over rows i ===
    testq   %rbx, %rbx
    je      .Lend
    xorl    %eax, %eax      # i = 0

.Louter:
    # Compute row pointer: &A[i*n]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx, 8), %rdx
    movq    %rdx, %r10      # save row start for y-update

    # --- Dot product: dot = sum(A[i*n+j] * x[j]) ---
    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    movq    %r14, %rsi      # rsi = x pointer (must be set before any jump)
    movq    %r12, %rcx
    shrq    $4, %rcx        # n/16
    je      .Ldot_4tail

.Ldot_16loop:
    vmovupd (%rdx), %ymm4
    vmulpd  (%rsi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%rdx), %ymm4
    vmulpd  32(%rsi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rdx), %ymm4
    vmulpd  64(%rsi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%rdx), %ymm4
    vmulpd  96(%rsi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $128, %rdx
    addq    $128, %rsi
    decq    %rcx
    jne     .Ldot_16loop

    # Sum the four accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # 4-at-a-time tail (at most 3 iterations)
    movq    %r12, %rcx
    andq    $15, %rcx
    shrq    $2, %rcx
    je      .Ldot_1tail

.Ldot_4tail:
    vmovupd (%rdx), %ymm4
    vmulpd  (%rsi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %rcx
    jne     .Ldot_4tail

    # Scalar tail (at most 3 iterations)
    movq    %r12, %rcx
    andq    $3, %rcx
    je      .Ldot_done

.Ldot_1tail:
    vmovsd  (%rdx), %xmm4
    vmulsd  (%rsi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jne     .Ldot_1tail

.Ldot_done:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = [a+c, b+d]
    vshufpd $0x01, %xmm0, %xmm0, %xmm1  # xmm1 = [b+d, a+c]
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0 = a+b+c+d

    # Store tmp[i]
    movsd   %xmm0, (%rbp, %rax, 8)

    # --- Y-update: y[j] += A[i*n+j] * tmp[i] ---
    vbroadcastsd %xmm0, %ymm0           # ymm0 = [t, t, t, t]
    movq    %r10, %rdx                  # rdx = row start
    movq    %r15, %rsi                  # rsi = y pointer (must be set before any jump)
    movq    %r12, %rcx
    shrq    $2, %rcx                    # n/4
    je      .Lyupd_tail

.Lyupd_loop:
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1        # t * A[j..j+3]
    vaddpd  (%rsi), %ymm1, %ymm2       # y[j..j+3] + t*A
    vmovupd %ymm2, (%rsi)
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %rcx
    jne     .Lyupd_loop

.Lyupd_tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    je      .Lyupd_done

.Lyupd_1tail:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jne     .Lyupd_1tail

.Lyupd_done:
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Louter

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
