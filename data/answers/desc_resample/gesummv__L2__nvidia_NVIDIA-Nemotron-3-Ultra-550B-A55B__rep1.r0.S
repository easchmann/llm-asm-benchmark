.section .text
.globl gesummv
.type gesummv, @function

gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to preserved registers
    movq    %rdi, %r10        # n
    movq    %rsi, %r11        # A
    movq    %rdx, %r14        # B
    movq    %rcx, %r13        # tmp
    movq    %r8,  %r12        # x
    movq    %r9,  %r15        # y

    # Keep alpha and beta in xmm2, xmm3 (caller-saved, but we preserve them)
    vmovsd  %xmm0, %xmm2      # alpha
    vmovsd  %xmm1, %xmm3      # beta

    # ------------------------------------------------------------------
    # First pass: tmp = A * x
    # ------------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.LouterA:
    cmpq    %r10, %rax
    jge     .LdoneA

    # Compute row pointer for A: rowA = A + i * n * 8
    movq    %rax, %rcx
    imulq   %r10, %rcx        # rcx = i * n
    leaq    (%r11, %rcx, 8), %rcx   # rcx = rowA

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator
    xorq    %rbx, %rbx        # j = 0

.LvecA:
    leaq    4(%rbx), %rdx
    cmpq    %r10, %rdx
    jg      .LscalarA

    vmovupd (%rcx, %rbx, 8), %ymm1      # load 4 elements of A row
    vmovupd (%r12, %rbx, 8), %ymm4      # load 4 elements of x
    vmulpd  %ymm1, %ymm1, %ymm4         # multiply
    vaddpd  %ymm0, %ymm0, %ymm1         # accumulate
    addq    $4, %rbx
    jmp     .LvecA

.LscalarA:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 %xmm1, %ymm0, 1
    vaddpd  %xmm0, %xmm0, %xmm1
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loopA:
    cmpq    %r10, %rbx
    jge     .LstoreA

    vmovsd  (%rcx, %rbx, 8), %xmm1      # A[i,j]
    vmovsd  (%r12, %rbx, 8), %xmm4      # x[j]
    vmulsd  %xmm1, %xmm1, %xmm4
    vaddsd  %xmm0, %xmm0, %xmm1
    incq    %rbx
    jmp     .Lscalar_loopA

.LstoreA:
    vmovsd  %xmm0, (%r13, %rax, 8)      # tmp[i] = sum
    incq    %rax
    jmp     .LouterA

.LdoneA:

    # ------------------------------------------------------------------
    # Second pass: y = alpha * tmp + beta * (B * x)
    # ------------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.LouterB:
    cmpq    %r10, %rax
    jge     .LdoneB

    # Compute row pointer for B: rowB = B + i * n * 8
    movq    %rax, %rcx
    imulq   %r10, %rcx
    leaq    (%r14, %rcx, 8), %rcx   # rcx = rowB

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbx, %rbx        # j = 0

.LvecB:
    leaq    4(%rbx), %rdx
    cmpq    %r10, %rdx
    jg      .LscalarB

    vmovupd (%rcx, %rbx, 8), %ymm1      # load 4 elements of B row
    vmovupd (%r12, %rbx, 8), %ymm4      # load 4 elements of x
    vmulpd  %ymm1, %ymm1, %ymm4
    vaddpd  %ymm0, %ymm0, %ymm1
    addq    $4, %rbx
    jmp     .LvecB

.LscalarB:
    vextractf128 %xmm1, %ymm0, 1
    vaddpd  %xmm0, %xmm0, %xmm1
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loopB:
    cmpq    %r10, %rbx
    jge     .Lcombine

    vmovsd  (%rcx, %rbx, 8), %xmm1      # B[i,j]
    vmovsd  (%r12, %rbx, 8), %xmm4      # x[j]
    vmulsd  %xmm1, %xmm1, %xmm4
    vaddsd  %xmm0, %xmm0, %xmm1
    incq    %rbx
    jmp     .Lscalar_loopB

.Lcombine:
    # xmm0 = B_i dot x
    vmovsd  (%r13, %rax, 8), %xmm1      # tmp[i]
    vmulsd  %xmm2, %xmm1, %xmm1         # alpha * tmp[i]
    vmulsd  %xmm3, %xmm0, %xmm0         # beta * (B_i dot x)
    vaddsd  %xmm1, %xmm1, %xmm0         # alpha*tmp[i] + beta*(B_i dot x)
    vmovsd  %xmm0, (%r15, %rax, 8)      # y[i]

    incq    %rax
    jmp     .LouterB

.LdoneB:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
