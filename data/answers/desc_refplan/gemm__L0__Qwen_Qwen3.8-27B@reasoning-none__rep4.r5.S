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
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp              # 16 bytes: alpha (8), beta (8)

    movsd   %xmm0, 0(%rsp)         # save alpha
    movsd   %xmm1, 8(%rsp)         # save beta

    # rbx = nj & ~3
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = ni, r13 = nj, r14 = nk
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14

    # r15 = C current row
    movq    %rcx, %r15
    # r8 = A current row (r8 is caller-saved, we can use it)
    # r9 = B base

    # ymm5 = beta
    vmovsd  8(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5

.L1_row:
    testq   %r12, %r12
    jle     .L1_end

    # === Scale C row by beta ===
    # Vector part
    movq    %rbx, %rax
    testq   %rax, %rax
    je      .L2_scale_scal
    leaq    (%r15), %rcx
.L2_scale_vec:
    vmovupd 0(%rcx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx)
    addq    $32, %rcx
    decq    %rax
    testq   %rax, %rax
    jne     .L2_scale_vec

.L2_scale_scal:
    # Scalar part: columns rbx to nj-1
    leaq    (%r15, %rbx, 8), %rcx
    movq    %r13, %rax
    subq    %rbx, %rax
    testq   %rax, %rax
    jle     .L2_scale_done
.L2_scale_scal_loop:
    movsd   8(%rsp), %xmm0
    movsd   0(%rcx), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, 0(%rcx)
    addq    $8, %rcx
    decq    %rax
    testq   %rax, %rax
    jne     .L2_scale_scal_loop

.L2_scale_done:

    # === K loop ===
    xorq    %r11, %r11

.L3_k:
    cmpq    %r14, %r11
    jge     .L3_k_end

    # s = alpha * A[i][k]
    movsd   0(%rsp), %xmm0          # alpha
    movsd   0(%r8, %r11, 8), %xmm1  # A[i][k]
    vmulpd  %xmm0, %xmm1, %xmm1     # xmm1 = s
    vbroadcastsd %xmm1, %ymm2       # ymm2 = s broadcast

    # B[k] row pointer
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r9, %rax, 8), %rax    # rax = &B[k][0]

    # Vector part: j=0..rbx-1 step 4
    movq    %rbx, %rcx
    testq   %rcx, %rcx
    je      .L4_k_scal
    leaq    (%r15), %rdx
.L4_k_vec:
    vmovupd 0(%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd 0(%rdx), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, 0(%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %rcx
    testq   %rcx, %rcx
    jne     .L4_k_vec

.L4_k_scal:
    # Scalar part: j=rbx..nj-1
    leaq    (%rax, %rbx, 8), %rcx   # &B[k][rbx]
    leaq    (%r15, %rbx, 8), %rdx   # &C[i][rbx]
    movq    %r13, %r10
    subq    %rbx, %r10
    testq   %r10, %r10
    jle     .L4_k_next
.L4_k_scal_loop:
    movsd   0(%rcx), %xmm1
    vmulpd  %xmm2, %xmm1, %xmm1     # s * B[k][j]
    movsd   0(%rdx), %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, 0(%rdx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r10
    testq   %r10, %r10
    jne     .L4_k_scal_loop

.L4_k_next:
    incq    %r11
    jmp     .L3_k

.L3_k_end:

    # Advance pointers
    movq    %r13, %rax
    leaq    (%r15, %rax, 8), %r15
    movq    %r14, %rax
    leaq    (%r8, %rax, 8), %r8

    decq    %r12
    jmp     .L1_row

.L1_end:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
