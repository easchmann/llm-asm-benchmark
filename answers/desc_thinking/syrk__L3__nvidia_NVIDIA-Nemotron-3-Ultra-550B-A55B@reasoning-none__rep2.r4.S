.text
.global syrk
.type syrk, @function
.align 16

syrk:
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta
    # RDX = C, RCX = A

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # n
    movq    %rsi, %r14        # m
    movq    %rdx, %r15        # C
    movq    %rcx, %r12        # A

    vmovsd  %xmm0, %xmm13     # alpha (scalar in xmm13)
    vmovsd  %xmm1, %xmm14     # beta  (scalar in xmm14)

    xorq    %rbx, %rbx        # i = 0

.L_i_outer:
    cmpq    %r13, %rbx
    jge     .L_all_done

    # A_i = A + i*m*8
    movq    %rbx, %r8
    imulq   %r14, %r8
    shlq    $3, %r8
    leaq    (%r12,%r8), %r8

    # C_i = C + i*n*8
    movq    %rbx, %rbp
    imulq   %r13, %rbp
    shlq    $3, %rbp
    leaq    (%r15,%rbp), %rbp

    xorq    %r9, %r9          # j = 0

.L_j_outer:
    cmpq    %rbx, %r9
    jg      .L_i_next

    # A_j = A + j*m*8
    movq    %r9, %r10
    imulq   %r14, %r10
    shlq    $3, %r10
    leaq    (%r12,%r10), %r10

    # C_ij = C_i + j*8
    leaq    (%rbp,%r9,8), %r11

    # Compute dot product: sum_k A[i][k] * A[j][k]
    vxorpd  %ymm15, %ymm15, %ymm15   # vector accumulator = 0
    vxorpd  %xmm12, %xmm12, %xmm12   # scalar accumulator = 0
    xorq    %rax, %rax        # k = 0

.L_k_vec_loop:
    leaq    4(%rax), %rdx
    cmpq    %r14, %rdx
    jg      .L_k_scalar_loop

    vmovupd (%r8,%rax,8), %ymm0     # A_i[k:k+3]
    vmovupd (%r10,%rax,8), %ymm1    # A_j[k:k+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm15, %ymm15
    addq    $4, %rax
    jmp     .L_k_vec_loop

.L_k_scalar_loop:
    cmpq    %r14, %rax
    jge     .L_k_done

    vmovsd  (%r8,%rax,8), %xmm0
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm12, %xmm12
    incq    %rax
    jmp     .L_k_scalar_loop

.L_k_done:
    # Horizontal sum of vector accumulator %ymm15 -> low 64 bits of %xmm15
    vextractf128 $1, %ymm15, %xmm0
    vaddpd  %xmm0, %xmm15, %xmm15
    vhaddpd %xmm15, %xmm15, %xmm15
    # Result in low 64 bits of %xmm15

    # Add scalar accumulation
    vaddsd  %xmm12, %xmm15, %xmm15

    # Load C[i][j], compute beta*C + alpha*dot
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0    # beta * C
    vmulsd  %xmm13, %xmm15, %xmm15  # alpha * dot
    vaddsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    incq    %r9
    jmp     .L_j_outer

.L_i_next:
    incq    %rbx
    jmp     .L_i_outer

.L_all_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
