.text
.globl heat3d
.type heat3d, @function

.section .rodata
.L0_125:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125

.section .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    leaq    0(,%rdi,2), %rdi      # rdi = 2*tsteps (number of half-steps)

    # Precompute constants
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15               # r15 = 8*n*n

    movq    %rsi, %r11
    salq    $3, %r11               # r11 = 8*n

    # Broadcast 0.125
    vmovdqa .L0_125(%rip), %ymm15

.L0_outer:
    # rdi = remaining half-steps
    # rdx = src, rcx = dst

    # i = 1 to n-2
    movq    $1, %r8
.L0_i:
    # j = 1 to n-2
    movq    $1, %r9
.L0_j:
    # Compute offset = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    salq    $3, %rax               # rax = offset in bytes

    # Compute the 5 source line pointers and dst line pointer
    movq    %rdx, %rbx
    addq    %rax, %rbx
    subq    %r15, %rbx             # rbx = src_i_minus

    movq    %rdx, %rbp
    addq    %rax, %rbp
    addq    %r15, %rbp             # rbp = src_i_plus

    movq    %rdx, %r12
    addq    %rax, %r12
    subq    %r11, %r12             # r12 = src_j_minus

    movq    %rdx, %r13
    addq    %rax, %r13
    addq    %r11, %r13             # r13 = src_j_plus

    movq    %rcx, %r14
    addq    %rax, %r14             # r14 = dst_center

    # k loop: vector part for k = 1, 5, 9, ... while k <= n-5
    # Then scalar for remaining k

    movq    $1, %r10
    movq    %rsi, %rax
    subq    $5, %rax               # rax = n-5 (max k for vector)
    cmpq    %rax, %r10
    jg      .L0_kscalar

.L0_kvec:
    # 8*k
    movq    %r10, %rax
    salq    $3, %rax               # rax = 8*k

    # center = (r12 + r11) + rax
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx      # rcx = center pointer

    # Load center
    vmovupd (%rcx), %ymm2          # ymm2 = c

    # Load i_plus = rbp + 8*k
    leaq    (%rbp,%rax), %rcx
    vmovupd (%rcx), %ymm0          # ymm0 = i_plus

    # Load i_minus = rbx + 8*k
    leaq    (%rbx,%rax), %rcx
    vmovupd (%rcx), %ymm1          # ymm1 = i_minus

    # d_i = i_plus - 2*c + i_minus
    vaddpd  %ymm2, %ymm2, %ymm3    # ymm3 = 2*c
    vsubpd  %ymm3, %ymm0, %ymm0    # ymm0 = i_plus - 2*c
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 = d_i

    # Load j_plus = r13 + 8*k
    leaq    (%r13,%rax), %rcx
    vmovupd (%rcx), %ymm1          # ymm1 = j_plus

    # Load j_minus = r12 + 8*k
    leaq    (%r12,%rax), %rcx
    vmovupd (%rcx), %ymm4          # ymm4 = j_minus

    # d_j = j_plus - 2*c + j_minus
    vsubpd  %ymm3, %ymm1, %ymm1    # ymm1 = j_plus - 2*c
    vaddpd  %ymm4, %ymm1, %ymm1    # ymm1 = d_j

    # Load k_plus = center + 8
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx
    leaq    8(%rcx), %rcx
    vmovupd (%rcx), %ymm4          # ymm4 = k_plus

    # Load k_minus = center - 8
    leaq    -8(%rcx), %rcx
    vmovupd (%rcx), %ymm5          # ymm5 = k_minus

    # d_k = k_plus - 2*c + k_minus
    vsubpd  %ymm3, %ymm4, %ymm4    # ymm4 = k_plus - 2*c
    vaddpd  %ymm5, %ymm4, %ymm4    # ymm4 = d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    vmulpd  %ymm15, %ymm0, %ymm0   # ymm0 = 0.125 * d_i
    vmulpd  %ymm15, %ymm1, %ymm1   # ymm1 = 0.125 * d_j
    vmulpd  %ymm15, %ymm4, %ymm4   # ymm4 = 0.125 * d_k
    vaddpd  %ymm0, %ymm1, %ymm0    # ymm0 = 0.125*(d_i + d_j)
    vaddpd  %ymm4, %ymm0, %ymm0    # ymm0 = 0.125*(d_i + d_j + d_k)
    vaddpd  %ymm2, %ymm0, %ymm0    # ymm0 = c + 0.125*(d_i + d_j + d_k)

    # Store to dst_center + 8*k
    leaq    (%r14,%rax), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r10
    movq    %rsi, %rax
    subq    $5, %rax               # rax = n-5
    cmpq    %rax, %r10
    jle     .L0_kvec

.L0_kscalar:
    # Scalar k loop: k from current r10 to n-2
    movq    %rsi, %rax
    subq    $2, %rax               # rax = n-2
    cmpq    %rax, %r10
    jg      .L0_nextj

.L0_kscal:
    # 8*k
    movq    %r10, %rax
    salq    $3, %rax               # rax = 8*k

    # center = (r12 + r11) + 8*k
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx      # rcx = center pointer

    # Load center
    movsd   (%rcx), %xmm2          # xmm2 = c

    # Load i_plus = rbp + 8*k
    leaq    (%rbp,%rax), %rcx
    movsd   (%rcx), %xmm0          # xmm0 = i_plus

    # Load i_minus = rbx + 8*k
    leaq    (%rbx,%rax), %rcx
    movsd   (%rcx), %xmm1          # xmm1 = i_minus

    # d_i = i_plus - 2*c + i_minus
    movsd   %xmm2, %xmm3
    addsd   %xmm2, %xmm3           # xmm3 = 2*c
    subsd   %xmm3, %xmm0           # xmm0 = i_plus - 2*c
    addsd   %xmm1, %xmm0           # xmm0 = d_i

    # d_j
    leaq    (%r13,%rax), %rcx
    movsd   (%rcx), %xmm1          # xmm1 = j_plus

    leaq    (%r12,%rax), %rcx
    movsd   (%rcx), %xmm4          # xmm4 = j_minus

    subsd   %xmm3, %xmm1           # xmm1 = j_plus - 2*c
    addsd   %xmm4, %xmm1           # xmm1 = d_j

    # d_k
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx
    leaq    8(%rcx), %rcx
    movsd   (%rcx), %xmm4          # xmm4 = k_plus

    leaq    -8(%rcx), %rcx
    movsd   (%rcx), %xmm5          # xmm5 = k_minus

    subsd   %xmm3, %xmm4           # xmm4 = k_plus - 2*c
    addsd   %xmm5, %xmm4           # xmm4 = d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    # Use the lower 64 bits of ymm15 for scalar multiply
    vmulsd  .L0_125(%rip), %xmm0, %xmm0   # xmm0 = 0.125 * d_i
    vmulsd  .L0_125(%rip), %xmm1, %xmm1   # xmm1 = 0.125 * d_j
    vmulsd  .L0_125(%rip), %xmm4, %xmm4   # xmm4 = 0.125 * d_k
    vaddsd  %xmm0, %xmm1, %xmm0           # xmm0 = 0.125*(d_i + d_j)
    vaddsd  %xmm4, %xmm0, %xmm0           # xmm0 = 0.125*(d_i + d_j + d_k)
    vaddsd  %xmm2, %xmm0, %xmm0           # xmm0 = c + 0.125*(d_i + d_j + d_k)

    # Store
    leaq    (%r14,%rax), %rcx
    movsd   %xmm0, (%rcx)

    addq    $1, %r10
    movq    %rsi, %rax
    subq    $2, %rax               # rax = n-2
    cmpq    %rax, %r10
    jle     .L0_kscal

.L0_nextj:
    addq    $1, %r9
    movq    %rsi, %rax
    subq    $2, %rax               # rax = n-2
    cmpq    %rax, %r9
    jle     .L0_j

    addq    $1, %r8
    movq    %rsi, %rax
    subq    $2, %rax               # rax = n-2
    cmpq    %rax, %r8
    jle     .L0_i

    # Swap src and dst
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %rdi
    jne     .L0_outer

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
