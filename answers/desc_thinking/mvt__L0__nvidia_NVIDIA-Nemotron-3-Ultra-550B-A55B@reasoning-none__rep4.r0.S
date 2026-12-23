.section .text
.global mvt
.type mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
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

    leaq    (%r11,%rdi,8), %rax        # base = A + i*8
    imulq   %rbp, %rax                 # base = A + i*n*8
    xorq    %rcx, %rcx                 # j = 0

.Linner1:
    leaq    (%rax,%rcx,8), %rdx        # &A[i*n + j]
    cmpq    %rbp, %rcx
    jge     .Lend_inner1

    # Process 4 doubles per iteration (AVX2 256-bit = 4 x double)
    vmovupd (%r14,%rcx,8), %ymm4       # load y_1[j..j+3]
    vmovupd (%rdx), %ymm5              # load A[i*n + j .. +3]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r14,%rcx,8), %ymm4     # y_1[j+4..j+7]
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r14,%rcx,8), %ymm4     # y_1[j+8..j+11]
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r14,%rcx,8), %ymm4     # y_1[j+12..j+15]
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rcx
    jmp     .Linner1

.Lend_inner1:
    # Horizontal reduction of the four accumulators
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
    # Access is column-major -> scalar inner loop with prefetch
    # -----------------------------------------------------------
    xorq    %rdi, %rdi        # i = 0
.Louter2:
    cmpq    %rbp, %rdi
    jge     .Lend_outer2

    vxorpd  %xmm0, %xmm0, %xmm0        # accumulator
    xorq    %rcx, %rcx                 # j = 0

.Linner2:
    cmpq    %rbp, %rcx
    jge     .Lend_inner2

    # Prefetch next cache lines
    prefetcht0 8(%r15,%rcx,8)
    leaq    (%r11,%rcx,8), %rax
    imulq   %rbp, %rax                 # row start = A + j*n*8
    addq    %rdi, %rax                 # + i
    leaq    (%rax,%rbp,8), %rdx        # not used, just address calc
    prefetcht0 (%rax,%rdi,8)

    vmovsd  (%r15,%rcx,8), %xmm1       # y_2[j]
    vmovsd  (%r11,%rcx,8), %xmm2       # A[j*n + i]  (wrong! need imul)
    # Correct address: A + (j*n + i)*8
    leaq    (%r11,%rcx,8), %rax
    imulq   %rbp, %rax
    vmovsd  (%rax,%rdi,8), %xmm2       # A[j*n + i]

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Linner2

.Lend_inner2:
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
