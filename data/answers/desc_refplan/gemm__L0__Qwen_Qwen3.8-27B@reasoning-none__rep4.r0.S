# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *B, const double *A)
# Actually: void gemm(long ni, long nj, long nk, double alpha, double beta,
#                     double *C, const double *A, const double *B)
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
    # Save alpha and beta to stack since we'll clobber xmm registers
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)       # save alpha
    movsd   %xmm1, 8(%rsp)       # save beta

    # rbx = nj & ~3 (vector column count)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # ymm5 = broadcast of beta
    vmovddup 8(%rsp), %ymm5

    # r12 = C pointer (current row)
    # r13 = A pointer (current row)
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14            # r14 = B base
    movq    %rdi, %r15            # r15 = ni (row counter)

.L1_row:
    testq   %r15, %r15
    jle     .L1_end

    # r12 = &C[i][0], r13 = &A[i][0]

    # === Scale C[i][j] by beta ===
    # Vector part
    movq    %rbx, %rax
    leaq    (%r12), %rdx

.L2_scale_vec:
    testq   %rax, %rax
    jle     .L2_scale_scal
    vload   0(%rdx), %ymm0
    vmulpd  %ymm5, %ymm0
    vstore  %ymm0, 0(%rdx)
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .L2_scale_vec

.L2_scale_scal:
    movq    %rsi, %rax            # remaining = nj - rbx
    movq    %rbx, %rdx
    subq    %rbx, %rax            # rax = nj - rbx (scalar count)
    leaq    (%r12, %rbx, 8), %rdx # rdx = &C[i][rbx]

.L2_scale_scal_loop:
    testq   %rax, %rax
    jle     .L2_scale_done
    movsd   0(%rdx), %xmm0
    vmulpd  8(%rsp), %xmm0
    movsd   %xmm0, 0(%rdx)
    addq    $8, %rdx
    decq    %rax
    jmp     .L2_scale_scal_loop

.L2_scale_done:

    # === K loop ===
    movq    $0, %r11              # k = 0
    movq    %r14, %r10            # r10 = &B[0][0]

.L3_k:
    cmpq    %rdx, %r11
    jge     .L3_k_end

    # s = alpha * A[i][k]
    leaq    (%r13, %r11, 8), %r16 # r16 = &A[i][k]
    movsd   0(%r16), %xmm0
    vmulpd  0(%rsp), %xmm0        # xmm0 = alpha * A[i][k]
    vmovddup %xmm0, %ymm0         # ymm0 = s in all 4 lanes

    # Vector part: C[i][j..j+3] += s * B[k][j..j+3]
    movq    %rbx, %rax
    leaq    (%r10), %rdx          # rdx = &B[k][0]
    leaq    (%r12), %r16          # r16 = &C[i][0]

.L4_k_vec:
    testq   %rax, %rax
    jle     .L4_k_scal
    vload   0(%rdx), %ymm1
    vmulpd  %ymm0, %ymm1          # ymm1 = s * B[k][j..j+3]
    vload   0(%r16), %ymm2
    vaddpd  %ymm1, %ymm2
    vstore  %ymm2, 0(%r16)
    addq    $32, %rdx
    addq    $32, %r16
    subq    $4, %rax
    jmp     .L4_k_vec

.L4_k_scal:
    movq    %rsi, %rax
    subq    %rbx, %rax            # remaining scalar columns
    leaq    (%r10, %rbx, 8), %rdx # rdx = &B[k][rbx]
    leaq    (%r12, %rbx, 8), %r16 # r16 = &C[i][rbx]

.L4_k_scal_loop:
    testq   %rax, %rax
    jle     .L4_k_next
    movsd   0(%rdx), %xmm1
    vmulpd  %xmm0, %xmm1          # xmm1 = s * B[k][j]
    addsd   0(%r16), %xmm1
    movsd   %xmm1, 0(%r16)
    addq    $8, %rdx
    addq    $8, %r16
    decq    %rax
    jmp     .L4_k_scal_loop

.L4_k_next:
    # Advance k and B row pointer
    incq    %r11
    leaq    (%r10, %rsi, 8), %r10 # r10 += nj*8
    jmp     .L3_k

.L3_k_end:

    # Advance to next row
    leaq    (%r12, %rsi, 8), %r12  # C row += nj*8
    leaq    (%r13, %rdx, 8), %r13  # A row += nk*8
    decq    %r15
    jmp     .L1_row

.L1_end:
    addq    $16, %rsp
    vzeroupper
    ret

    .size gemm, .-gemm
