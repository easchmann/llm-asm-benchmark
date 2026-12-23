    .section .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8,  %rbx          # rbx = q
    movq    %r9,  %rbp          # rbp = p
    movq    72(%rsp), %r10      # r10 = r

    # --- Zero s[0..m-1] ---
    vpxor   %xmm0, %xmm0
    movq    %r12, %rax
    andq    $-4, %rax           # rax = m & ~3
    movq    %r15, %rcx          # rcx = s pointer

.Lzv:
    testq   %rax, %rax
    jz      .Lzt
    vmovupd %xmm0, (%rcx)
    vmovupd %xmm0, 16(%rcx)
    addq    $32, %rcx
    subq    $4, %rax
    jmp     .Lzv

.Lzt:
    movq    %r12, %rax
    andq    $3, %rax            # rax = m % 4
    testq   %rax, %rax
    jz      .Los
.Lztl:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lztl

    # --- Main loop over i = 0..n-1 ---
.Los:
    xorq    %r8, %r8            # i = 0
.Lo:
    cmpq    %r13, %r8
    jge     .Ld

    # Broadcast r[i] to ymm0 = [r_i, r_i, r_i, r_i]
    vmovsd  8(%r10, %r8, 1), %xmm0
    vpermilpd $0, %xmm0, %xmm0  # [r_i, r_i]
    vmovapd %xmm0, %ymm0        # [r_i, r_i, 0, 0]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # [r_i, r_i, r_i, r_i]

    # Compute row pointer: A + i*m
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %rax   # rax = &A[i*m]

    movq    %r15, %rdx              # rdx = s
    movq    %rbp, %rsi              # rsi = p
    vpxor   %xmm5, %xmm5            # dot accumulator = 0

    # Inner vectorized loop (4 doubles at a time)
    movq    %r12, %rcx
    andq    $-4, %rcx
    testq   %rcx, %rcx
    jz      .Lit

.Liv:
    vmovupd (%rax), %ymm1           # A_vec
    vmovupd (%rdx), %ymm2           # s_vec
    vmovupd (%rsi), %ymm3           # p_vec

    # s_vec += r_i * A_vec
    vmulpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    # dot += sum(A_vec * p_vec)
    vmulpd  %ymm1, %ymm3, %ymm4     # [a*c, b*d, e*f, g*h]
    vextractf128 $1, %ymm4, %xmm6   # high 128
    vaddpd    %xmm6, %xmm4, %xmm4   # [a*c+e*f, b*d+g*h]
    vpermilpd $5, %xmm4, %xmm6      # [b*d+g*h, a*c+e*f]
    vaddpd    %xmm6, %xmm4, %xmm4   # [total, total]
    vaddpd    %xmm4, %xmm5, %xmm5   # accumulate

    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
    jnz     .Liv

    # Inner scalar tail
.Lit:
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lsq

.Litl:
    vmovsd  (%rax), %xmm1           # A[j]
    vmovsd  (%rdx), %xmm2           # s[j]
    vmovsd  (%rsi), %xmm3           # p[j]
    # dot += A[j] * p[j]
    vmulsd  %xmm1, %xmm3, %xmm4
    vpermilpd $0, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm5, %xmm5
    # s[j] += r_i * A[j]
    vmulsd  %xmm1, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .Litl

    # Store q[i] = dot
.Lsq:
    vmovsd  %xmm5, 8(%rbx, %r8, 1)
    addq    $1, %r8
    jmp     .Lo

.Ld:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size bicg, .-bicg
