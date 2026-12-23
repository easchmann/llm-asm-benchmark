.text
.globl trmm
.type trmm, @function

trmm:
    # System V calling convention:
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %rdi, %r11        # r11 = m
    movq    %rsi, %r12        # r12 = n
    movq    %rdx, %r13        # r13 = A_base
    movq    %rcx, %r14        # r14 = B_base

    # Compute n & ~3 (number of elements in vector part)
    movq    %r12, %r15
    andq    $-4, %r15         # r15 = n & ~3

    # Broadcast alpha to ymm0
    vmovapd %xmm0, %xmm0
    vpermilpd $0, %xmm0, %xmm0
    vinsertf128 $0, %xmm0, %ymm0, %ymm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # i = 0
    xorl    %r9d, %r9d

.outer:
    cmpq    %r11, %r9
    jge     .done

    # Compute &B[i][0] = B_base + 8*i*n
    movq    %r12, %r8
    imulq   %r9, %r8
    salq    $3, %r8
    addq    %r14, %r8         # r8 = &B[i][0]

    # Scale row i by alpha first (since we're adding terms, we need to be careful)
    # Actually, the formula is: B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
    # So we should first accumulate the sum, then scale.
    # Let me reconsider: B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_old[k][j])
    # Since we're overwriting B in place, and we process i in increasing order,
    # when we compute row i, rows k > i have not been overwritten yet.
    # So we should accumulate: result = B[i][j] + sum_{k>i} A[k][i]*B[k][j], then multiply by alpha.

    # Let's accumulate into a temporary, or do it in place with the sum.
    # Actually, we can do: B[i][j] += A[k][i] * B[k][j] for each k, then scale B[i][j] by alpha.

    # k loop: for k = i+1 to m-1
    movq    %r9, %r10
    incq    %r10              # k = i+1

    cmpq    %r11, %r10
    jge     .scale_row        # if k >= m, skip k loop

    # Initialize pointers for k = i+1
    # rax = &A[k][i] = A_base + 8*(k*m + i)
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax        # rax = &A[k][i]

    # rbx = &B[k][0] = B_base + 8*k*n
    movq    %r10, %rbx
    imulq   %r12, %rbx
    salq    $3, %rbx
    addq    %r14, %rbx        # rbx = &B[k][0]

.k_loop:
    # Load A[k][i] and broadcast to ymm1
    vmovsd  (%rax), %xmm2
    vpermilpd $0, %xmm2, %xmm2
    vinsertf128 $0, %xmm2, %ymm1, %ymm1
    vinsertf128 $1, %xmm2, %ymm1, %ymm1

    # Vector part: j = 0 to r15-1, step 4
    testq   %r15, %r15
    je      .scalar_part

    movq    $0, %rcx
.vec_loop:
    vmovupd (%rbx, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r8, %rcx, 8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r8, %rcx, 8)
    addq    $32, %rcx
    cmpq    %r15, %rcx
    jl      .vec_loop

.scalar_part:
    # Check if there are scalar elements
    cmpq    %r12, %r15
    je      .next_k

    movq    %r15, %rcx
.sc_loop:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rbx, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r8, %rcx, 8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %rcx, 8)
    addq    $8, %rcx
    cmpq    %r12, %rcx
    jl      .sc_loop

.next_k:
    # Advance to next k
    lea     8(%rax, %r11), %rax      # rax += 8*m
    lea     8(%rbx, %r12), %rbx      # rbx += 8*n
    incq    %r10
    cmpq    %r11, %r10
    jl      .k_loop

.scale_row:
    # Scale row i by alpha
    testq   %r15, %r15
    je      .sc_scale

    movq    $0, %rcx
.vec_scale:
    vmovupd (%r8, %rcx, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %rcx, 8)
    addq    $32, %rcx
    cmpq    %r15, %rcx
    jl      .vec_scale

.sc_scale:
    cmpq    %r12, %r15
    je      .next_i

    movq    %r15, %rcx
.sc_scale_loop:
    vmovsd  (%r8, %rcx, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %rcx, 8)
    addq    $8, %rcx
    cmpq    %r12, %rcx
    jl      .sc_scale_loop

.next_i:
    incq    %r9
    jmp     .outer

.done:
    vzeroupper
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size trmm, .-trmm
