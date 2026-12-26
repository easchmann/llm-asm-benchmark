    .text
    .p2align 4
    .globl syrk
    .type syrk, @function
syrk:
    # Arguments:
    #   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    #   rdx = C, rcx = A
    pushq   %r12
    pushq   %r13
    pushq   %r15
    pushq   %rbx
    pushq   %rbp

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # m
    movq    %rcx, %r15              # base of A
    movq    %rcx, %rbp              # current row A[i]
    movq    %rdx, %r10              # current row C[i]

    leaq    0(,%rsi,8), %r8         # A row stride in bytes
    leaq    0(,%rdi,8), %r9         # C row stride in bytes

    xorl    %ebx, %ebx              # i = 0

.Lsyrk_i:
    movq    %r15, %r11              # current row A[j], j = 0
    xorl    %edi, %edi              # j = 0

.Lsyrk_j:
    # Compute dot(A[i], A[j]) in ymm2, four elements at a time.
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %esi, %esi              # k = 0
    movq    %r13, %rax
    andq    $-4, %rax               # largest multiple of 4 <= m

.Lsyrk_k_vector:
    cmpq    %rax, %rsi
    jge     .Lsyrk_reduce

    vmovupd (%rbp,%rsi,8), %ymm3
    vmovupd (%r11,%rsi,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rsi
    jmp     .Lsyrk_k_vector

.Lsyrk_reduce:
    # Sum the four vector accumulator lanes into the low scalar lane.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lsyrk_k_tail:
    cmpq    %r13, %rsi
    jge     .Lsyrk_store

    vmovsd  (%rbp,%rsi,8), %xmm3
    vmulsd  (%r11,%rsi,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rsi
    jmp     .Lsyrk_k_tail

.Lsyrk_store:
    # C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%rdi,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rdi,8)

    incq    %rdi
    addq    %r8, %r11               # advance to A[j+1]
    cmpq    %rbx, %rdi
    jle     .Lsyrk_j                # continue while j <= i

    incq    %rbx
    addq    %r8, %rbp               # advance to A[i+1]
    addq    %r9, %r10               # advance to C[i+1]
    cmpq    %r12, %rbx
    jl      .Lsyrk_i

    vzeroupper
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r13
    popq    %r12
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
