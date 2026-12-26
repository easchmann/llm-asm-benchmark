.section .text
.global mvt
.type mvt, @function
mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # n
    movq    %rsi, %r12        # x1
    movq    %rdx, %r13        # x2
    movq    %rcx, %r14        # y_1
    movq    %r8,  %r15        # y_2
    movq    %r9,  %r11        # A

    # -----------------------------------------------------------
    # First double loop: x1[i] += sum_j A[i*n + j] * y_1[j]
    # -----------------------------------------------------------
    xorq    %rdi, %rdi        # i = 0
.Louter1:
    cmpq    %rbp, %rdi
    jge     .Lend_outer1

    vxorpd  %ymm0, %ymm0, %ymm0        # acc0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1        # acc1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2        # acc2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3        # acc3 = 0

    # base = A + i*n*8
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r11,%rax,8), %rax
    xorq    %rcx, %rcx                 # j = 0

.Linner1:
    cmpq    %rbp, %rcx
    jge     .Lend_inner1

    # Check if we can process 16 elements (4 ymm loads)
    leaq    16(%rcx), %rdx
    cmpq    %rbp, %rdx
    jg      .Linner1_tail

    # Process 16 doubles per iteration (4 AVX2 256-bit loads)
    vmovupd (%r14,%rcx,8), %ymm4       # load y_1[j..j+3]
    vmovupd (%rax,%rcx,8), %ymm5       # load A[i*n + j .. +3]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r14,%rcx,8), %ymm4     # y_1[j+4..j+7]
    vmovupd 32(%rax,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r14,%rcx,8), %ymm4     # y_1[j+8..j+11]
    vmovupd 64(%rax,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r14,%rcx,8), %ymm4     # y_1[j+12..j+15]
    vmovupd 96(%rax,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rcx
    jmp     .Linner1

.Linner1_tail:
    # Scalar tail loop
    vmovsd  (%r14,%rcx,8), %xmm4
    vmovsd  (%rax,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rcx
    jmp     .Linner1

.Lend_inner1:
    # Horizontal reduction of the four ymm accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Sum the 4 lanes of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Add to x1[i]
    vmovsd  (%r12,%rdi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rdi,8)

    incq    %rdi
    jmp     .Louter1

.Lend_outer1:

    # -----------------------------------------------------------
    # Second double loop: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Vectorize across j with 4 j-accumulators
    # -----------------------------------------------------------
    xorq    %rdi, %rdi        # i = 0
.Louter2:
    cmpq    %rbp, %rdi
    jge     .Lend_outer2

    vxorpd  %xmm0, %xmm0, %xmm0        # accumulator for this i

    xorq    %rcx, %rcx                 # j = 0
.Linner2:
    # Process 4 elements of j at a time
    leaq    4(%rcx), %rax
    cmpq    %rbp, %rax
    jg      .Linner2_tail

    # row_base = A + j*n*8
    movq    %rcx, %rax
    imulq   %rbp, %rax
    leaq    (%r11,%rax,8), %rax

    # Load 4 y_2 values
    vmovupd (%r15,%rcx,8), %xmm1       # y_2[j..j+3]
    # Broadcast each to a ymm register for multiply
    # We'll use scalar operations on xmm for simplicity and correctness
    vmovsd  (%rax,%rdi,8), %xmm2       # A[j*n + i]
    vmulsd  %xmm1, %xmm2, %xmm2        # y_2[j] * A[j*n + i]
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  8(%r15,%rcx,8), %xmm1      # y_2[j+1]
    vmovsd  8(%rax,%rdi,8), %xmm2      # A[(j+1)*n + i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  16(%r15,%rcx,8), %xmm1     # y_2[j+2]
    vmovsd  16(%rax,%rdi,8), %xmm2     # A[(j+2)*n + i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  24(%r15,%rcx,8), %xmm1     # y_2[j+3]
    vmovsd  24(%rax,%rdi,8), %xmm2     # A[(j+3)*n + i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $4, %rcx
    jmp     .Linner2

.Linner2_tail:
    cmpq    %rbp, %rcx
    jge     .Lend_inner2

    # row_base = A + j*n*8
    movq    %rcx, %rax
    imulq   %rbp, %rax
    leaq    (%r11,%rax,8), %rax

    vmovsd  (%r15,%rcx,8), %xmm1       # y_2[j]
    vmovsd  (%rax,%rdi,8), %xmm2       # A[j*n + i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .Linner2_tail

.Lend_inner2:
    # Add to x2[i]
    vmovsd  (%r13,%rdi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rdi,8)

    incq    %rdi
    jmp     .Louter2

.Lend_outer2:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
