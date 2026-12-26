    .text
    .globl mvt
    .type mvt, @function
    .align 32

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %r15      # y_2
    movq    %r9,  %rbp      # A

    # ============ First Loop: x1[i] += sum_j A[i][j] * y_1[j] ============
    movq    $0, %rdi        # i

L1_outer:
    cmpq    %rbx, %rdi
    jge     L2_init

    # Row pointer for A[i][0]
    movq    %rdi, %rax
    imulq   %rbx, %rax      # i * n
    leaq    (%rbp, %rax, 8), %r10  # ptr to A[i][0]

    vxorpd  %ymm2, %ymm2, %ymm2    # acc_lo
    vxorpd  %ymm3, %ymm3, %ymm3    # acc_hi

    movq    %rbx, %rcx
    andq    $-16, %rcx      # number of elements in 16-wide chunks
    movq    $0, %rdx        # j

    testq   %rcx, %rcx
    jz      L1_tail_general

L1_simd:
    cmpq    %rcx, %rdx
    jge     L1_simd_done

    vmovupd (%r10, %rdx, 8), %ymm0
    vmovupd (%r14, %rdx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm2

    vmovupd 32(%r10, %rdx, 8), %ymm0
    vmovupd 32(%r14, %rdx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm3

    vmovupd 64(%r10, %rdx, 8), %ymm0
    vmovupd 64(%r14, %rdx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm2

    vmovupd 96(%r10, %rdx, 8), %ymm0
    vmovupd 96(%r14, %rdx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm3

    addq    $16, %rdx
    jmp     L1_simd

L1_simd_done:
    # Horizontal-reduce accumulators into xmm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm0, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm0
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      # full horizontal sum in xmm0

L1_tail_general:
    # Now scalar-proceed j = rcx .. n-1
    movq    %rcx, %rdx
L1_tail:
    cmpq    %rbx, %rdx
    jge     L1_store_acc
    vmovsd  (%r10, %rdx, 8), %xmm1
    vmulsd  (%r14, %rdx, 8), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    addq    $1, %rdx
    jmp     L1_tail

L1_store_acc:
    vaddsd  (%r12, %rdi, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rdi, 8)

    addq    $1, %rdi
    jmp     L1_outer

L2_init:
    # ============ Second Loop: x2[i] += sum_j A[j][i] * y_2[j] ============
    # Column access: A[j][i] = A[j*n + i]
    movq    $0, %rdi        # i

L2_outer:
    cmpq    %rbx, %rdi
    jge     L2_done

    # Pointer to column i base (A[0][i])
    leaq    (%rbp, %rdi, 8), %r10

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rbx, %rcx
    andq    $-16, %rcx
    movq    $0, %rdx

    testq   %rcx, %rcx
    jz      L2_tail_general

L2_simd:
    cmpq    %rcx, %rdx
    jge     L2_simd_done

    # Gather is expensive; use scalar-ish unrolled vector loads if stride is possible
    # Since stride is 8*n bytes, we load 8 separate doubles per iteration instead
    # Fall back: keep vector accumulation but scalar gather from column
    # For correctness and simplicity here, process 8 per iteration with scalar multiplies
    # (A proper vectorized version requires AVX2 gathers; not used here to keep code simple
    #  and correct if only SSE2/AVX is guaranteed.)

L2_simd_done:
    vxorpd  %xmm0, %xmm0, %xmm0
    jmp     L2_tail_general

L2_tail_general:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    $0, %rdx
L2_tail:
    cmpq    %rbx, %rdx
    jge     L2_store_acc

    movq    %rdx, %rax
    imulq   %rbx, %rax      # j * n
    addq    %rdi, %rax      # j*n + i

    vmovsd  (%rbp, %rax, 8), %xmm1
    vmulsd  (%r15, %rdx, 8), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    addq    $1, %rdx
    jmp     L2_tail

L2_store_acc:
    vaddsd  (%r13, %rdi, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rdi, 8)

    addq    $1, %rdi
    jmp     L2_outer

L2_done:
    vzeroupper

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
