    .text
    .globl mm3
    .type mm3, @function

    # Compute X = P * Q, where X is M-by-N, P is M-by-K, and Q is K-by-N.
    # MREG, NREG, and PREG contain M, N, and K respectively.
    # XMEM, PMEM, and QMEM are stack locations containing the matrix pointers.
    .macro MATMUL MREG, NREG, PREG, XMEM, PMEM, QMEM
    movq    \PMEM, %r8              # Current row of P
    movq    \QMEM, %r9              # Base of Q
    movq    \XMEM, %r10             # Current row of X
    movq    \NREG, %rdi
    shlq    $3, %rdi                # Q/X row size in bytes
    xorl    %r11d, %r11d            # i = 0

.Lmm_i\@:
    # Zero the current output row.
    xorl    %eax, %eax
.Lmm_zero\@:
    movq    $0, (%r10,%rax,8)
    incq    %rax
    cmpq    \NREG, %rax
    jl      .Lmm_zero\@

    xorl    %ecx, %ecx              # k = 0
    movq    %r9, %rdx               # Current row of Q

.Lmm_k\@:
    vbroadcastsd (%r8,%rcx,8), %ymm0
    xorl    %esi, %esi              # j = 0

.Lmm_vector_test\@:
    movq    \NREG, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .Lmm_scalar_start\@

    vmovupd (%rdx,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rsi,8)
    addq    $4, %rsi
    jmp     .Lmm_vector_test\@

.Lmm_scalar_start\@:
    # The low element of xmm0 still contains P[i,k].
.Lmm_scalar_test\@:
    cmpq    \NREG, %rsi
    jge     .Lmm_k_done\@

    vmovsd  (%rdx,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r10,%rsi,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rsi,8)
    incq    %rsi
    jmp     .Lmm_scalar_test\@

.Lmm_k_done\@:
    incq    %rcx
    addq    %rdi, %rdx              # Next row of Q
    cmpq    \PREG, %rcx
    jl      .Lmm_k\@

    movq    \PREG, %rax
    shlq    $3, %rax
    addq    %rax, %r8               # Next row of P
    addq    %rdi, %r10              # Next row of X
    incq    %r11
    cmpq    \MREG, %r11
    jl      .Lmm_i\@
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8, %rbx               # nm
    movq    %r9, -48(%rbp)          # E

    # Stack arguments:
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F
    # 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

    # E = A * B
    MATMUL %r12, %r13, %r14, -48(%rbp), 16(%rbp), 24(%rbp)

    # F = C * D
    MATMUL %r13, %r15, %rbx, 32(%rbp), 40(%rbp), 48(%rbp)

    # G = E * F
    MATMUL %r12, %r15, %r13, 56(%rbp), -48(%rbp), 32(%rbp)

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
