# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64 ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = C
#   r8  = A
#   r9  = B
#   xmm0 = alpha
#   xmm1 = beta

    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp           # Save area: 32 bytes (alpha, beta, nj, nk)

    # Save alpha, beta, nj, nk to stack
    movsd   %xmm0, 0(%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)       # beta
    movq    %rsi, 16(%rsp)       # nj
    movq    %rdx, 24(%rsp)       # nk

    # rbx = nj & ~3 (number of columns in vector part)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # ymm5 = broadcast of beta
    # First load beta into a YMM register
    vmovsd  8(%rsp), %xmm5
    # Now broadcast to YMM
    vblendpd $240, %xmm5, %xmm5, %ymm5

    # r12 = C pointer (current row)
    # r13 = A pointer (current row)
    # r14 = ni
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %rdi, %r14

.L1_row:
    testq   %r14, %r14
    jle     .L1_end

    # r12 = &C[i][0], r13 = &A[i][0]

    # === Scale C[i][j] by beta ===
    # Vector part: process 4 doubles at a time
    testq   %rbx, %rbx
    je      .L2_scale_scal_done

    leaq    (%r12), %rax         # rax = &C[i][0]
    movq    %rbx, %rcx           # rcx = count of 4-double groups

.L2_scale_vec:
    testq   %rcx, %rcx
    jle     .L2_scale_scal_done
    vmovupd 0(%rax), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    decq    %rcx
    jmp     .L2_scale_vec

.L2_scale_scal_done:
    # Scalar part: remaining columns
    movq    16(%rsp), %rax
    subq    %rbx, %rax           # rax = nj - rbx
    testq   %rax, %rax
    je      .L2_scale_done
    leaq    (%r12, %rbx, 8), %rcx # rcx = &C[i][rbx]

.L2_scale_scal_loop:
    testq   %rax, %rax
    jle     .L2_scale_done
    movsd   0(%rcx), %xmm0
    vmulpd  8(%rsp), %xmm0, %xmm0
    movsd   %xmm0, 0(%rcx)
    addq    $8, %rcx
    decq    %rax
    jmp     .L2_scale_scal_loop

.L2_scale_done:

    # === K loop ===
    xorq    %r11, %r11           # k = 0
    movq    %r9, %r10            # r10 = &B[0][0]
    movq    24(%rsp), %r15       # r15 = nk

.L3_k:
    cmpq    %r15, %r11
    jge     .L3_k_end

    # s = alpha * A[i][k]
    movsd   0(%r13, %r11, 8), %xmm0
    vmulpd  0(%rsp), %xmm0, %xmm0        # xmm0 = alpha * A[i][k]
    # Broadcast s to ymm2
    vblendpd $240, %xmm0, %xmm0, %ymm2   # ymm2 = s in all 4 lanes

    # Vector part: C[i][j..j+3] += s * B[k][j..j+3]
    testq   %rbx, %rbx
    je      .L4_k_scal_done

    leaq    (%r10), %rax         # rax = &B[k][0]
    leaq    (%r12), %rcx         # rcx = &C[i][0]
    movq    %rbx, %r8            # r8 = count of 4-double groups

.L4_k_vec:
    testq   %r8, %r8
    jle     .L4_k_scal_done
    vmovupd 0(%rax), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1          # ymm1 = s * B[k][j..j+3]
    vmovupd 0(%rcx), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, 0(%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r8
    jmp     .L4_k_vec

.L4_k_scal_done:
    # Scalar part: remaining columns
    movq    16(%rsp), %rax
    subq    %rbx, %rax           # rax = nj - rbx
    testq   %rax, %rax
    je      .L4_k_next
    leaq    (%r10, %rbx, 8), %rcx # rcx = &B[k][rbx]
    leaq    (%r12, %rbx, 8), %r8  # r8 = &C[i][rbx]

.L4_k_scal_loop:
    testq   %rax, %rax
    jle     .L4_k_next
    movsd   0(%rcx), %xmm1
    vmulpd  0(%rsp), %xmm1, %xmm1          # Wait, this should use s, not alpha
    # Actually, we need to compute s * B[k][j]
    # But s = alpha * A[i][k], which is in xmm0
    # Let me fix this
    vmovsd  %xmm0, %xmm4
    vmulpd  %xmm1, %xmm4, %xmm4          # xmm4 = s * B[k][j]
    movsd   0(%r8), %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, 0(%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rax
    jmp     .L4_k_scal_loop

.L4_k_next:
    # Advance k and B row pointer
    incq    %r11
    movq    16(%rsp), %rax       # rax = nj
    leaq    (%r10, %rax, 8), %r10 # r10 += nj*8
    jmp     .L3_k

.L3_k_end:

    # Advance to next row
    movq    16(%rsp), %rax       # rax = nj
    leaq    (%r12, %rax, 8), %r12  # C row += nj*8
    movq    24(%rsp), %rax       # rax = nk
    leaq    (%r13, %rax, 8), %r13  # A row += nk*8

    decq    %r14
    jmp     .L1_row

.L1_end:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
