# x86-64 AVX2 implementation of syrk
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C is n x n, A is n x m, row-major. Update lower triangle of C: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j<=i.

.section .text
.global syrk
.type syrk, @function
.align 16
syrk:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Allocate stack space to save callee-saved XMM registers (xmm8, xmm9)
    subq    $32, %rsp
    vmovdqu %xmm8, (%rsp)
    vmovdqu %xmm9, 16(%rsp)

    # Move arguments to preserved registers
    movq    %rdi, %rbx          # n
    movq    %rsi, %rbp          # m
    movq    %rdx, %r12          # C
    movq    %rcx, %r13          # A
    # alpha in xmm0, beta in xmm1 -> save to xmm8, xmm9
    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    xorq    %r14, %r14          # i = 0

.Louter_loop:
    cmpq    %rbx, %r14
    jge     .Louter_end

    # Compute base address of A[i] = A + i * m * 8
    movq    %r14, %rax
    imulq   %rbp, %rax          # i * m
    leaq    (%r13,%rax,8), %r8  # r8 = A_i

    # Compute base address of C[i] = C + i * n * 8
    movq    %r14, %rax
    imulq   %rbx, %rax          # i * n
    leaq    (%r12,%rax,8), %r9  # r9 = C_i

    xorq    %r15, %r15          # j = 0

.Linner_loop:
    cmpq    %r14, %r15
    jg      .Linner_end         # j > i, done with this row

    # Compute address of A[j] = A + j * m * 8
    movq    %r15, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax,8), %r10 # r10 = A_j

    # Address of C[i][j] = C_i + j*8
    leaq    (%r9,%r15,8), %r11  # r11 = &C[i][j]

    # Dot product of A_i and A_j (length m) using AVX2 (4 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator (4 lanes)
    xorq    %rax, %rax          # k = 0

.Lk_loop:
    cmpq    %rbp, %rax
    jge     .Lk_tail            # finished main vector loop

    leaq    4(%rax), %rcx
    cmpq    %rbp, %rcx
    jg      .Lk_tail            # less than 4 elements left

    # Load 4 doubles from A_i and A_j
    vmovupd (%r8,%rax,8), %ymm1
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lk_loop

.Lk_tail:
    # Handle remaining 0-3 elements with scalar code, accumulate into correct lanes
    vxorpd  %xmm3, %xmm3, %xmm3 # tail lane 0
    vxorpd  %xmm4, %xmm4, %xmm4 # tail lane 1
    vxorpd  %xmm5, %xmm5, %xmm5 # tail lane 2

    cmpq    %rbp, %rax
    jge     .Lk_add_tail
    vmovsd  (%r8,%rax,8), %xmm6
    vmovsd  (%r10,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vmovq   %xmm6, %xmm3
    incq    %rax

    cmpq    %rbp, %rax
    jge     .Lk_add_tail
    vmovsd  (%r8,%rax,8), %xmm6
    vmovsd  (%r10,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vmovq   %xmm6, %xmm4
    incq    %rax

    cmpq    %rbp, %rax
    jge     .Lk_add_tail
    vmovsd  (%r8,%rax,8), %xmm6
    vmovsd  (%r10,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vmovq   %xmm6, %xmm5
    incq    %rax

.Lk_add_tail:
    # Add tail contributions to vector accumulator ymm0
    # Build low 128 bits: [tail0, tail1]
    vmovq   %xmm3, %xmm6        # xmm6[0] = tail0
    vmovq   %xmm4, %xmm7        # xmm7[0] = tail1
    vunpcklpd %xmm6, %xmm7, %xmm6   # xmm6 = [tail0, tail1]  (src1=tail0, src2=tail1)
    # Build high 128 bits: [tail2, 0]
    vmovq   %xmm5, %xmm7        # xmm7[0] = tail2
    vxorpd  %xmm5, %xmm5, %xmm5 # zero
    vunpcklpd %xmm7, %xmm5, %xmm7   # xmm7 = [tail2, 0]      (src1=tail2, src2=0)
    # Combine into ymm1 and add
    vxorpd  %ymm1, %ymm1, %ymm1
    vinsertf128 $0, %xmm6, %ymm1, %ymm1
    vinsertf128 $1, %xmm7, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Multiply by alpha (xmm8)
    vmulsd  %xmm8, %xmm0, %xmm0

    # Load C[i][j], multiply by beta (xmm9), add, store
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    incq    %r15
    jmp     .Linner_loop

.Linner_end:
    incq    %r14
    jmp     .Louter_loop

.Louter_end:
    # Restore callee-saved XMM registers
    vmovdqu (%rsp), %xmm8
    vmovdqu 16(%rsp), %xmm9
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
