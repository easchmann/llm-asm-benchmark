# x86-64 Linux, AT&T syntax
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#          double *C, const double *A, const double *B)
#
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = alpha
#   %r8  = beta
#   %r9  = C
#   [rsp+0] = A
#   [rsp+8] = B

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp  # space for A and B

    # Save parameters
    movq    %rdi, %r10         # r10 = ni
    movq    %rsi, %r11         # r11 = nj
    movq    %rdx, %r12         # r12 = nk
    movq    %r9,  %r13         # r13 = C
    movq    8(%rbp), %r14      # r14 = A
    movq    16(%rbp), %r15     # r15 = B

    # Load alpha and beta into YMM registers (broadcast)
    # First, move scalar to XMM, then broadcast to YMM
    movsd   %rcx, %xmm0        # xmm0 = alpha
    vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha broadcast

    movsd   %r8, %xmm1         # xmm1 = beta
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta broadcast

    # i loop
    xorl    %ebx, %ebx         # i = 0

.Li_check:
    cmpq    %rbx, %r10
    jge     .Ldone

    # Compute &C[i][0] = C + i * nj * 8
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13, %rax, 8), %rax  # rax = &C[i][0]

    # Compute &A[i][0] = A + i * nk * 8
    movq    %rbx, %rcx
    imulq   %r12, %rcx
    leaq    (%r14, %rcx, 8), %rcx  # rcx = &A[i][0]

    # Phase 1: C[i][j] *= beta for j = 0..nj-1
    # Save rax (C_i pointer) in rsi temporarily? No, let's use a different approach.
    # We'll use rsi as the pointer and r12 as count... wait r12 is nk.
    # Let me use: rsi = pointer to C[i][0], rcx = remaining count
    # But rcx has A_i. Let me save A_i in r8.
    movq    %rcx, %r8          # r8 = A_i pointer
    movq    %rax, %rsi         # rsi = C_i pointer
    movq    %r11, %rcx         # rcx = nj (count)

    # Vector part: process 4 at a time
    movq    %rcx, %rdx
    shrq    $2, %rdx           # rdx = nj / 4

.Lbeta_vec_loop:
    testq   %rdx, %rdx
    je      .Lbeta_tail
    vmovups (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rdx
    jmp     .Lbeta_vec_loop

.Lbeta_tail:
    # Handle remaining nj % 4 elements
    movq    %r11, %rdx
    andq    $3, %rdx           # rdx = nj % 4

.Lbeta_tail_loop:
    testq   %rdx, %rdx
    je      .Lbeta_done
    vmulsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdx
    jmp     .Lbeta_tail_loop

.Lbeta_done:
    # Restore rax = C_i pointer
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13, %rax, 8), %rax  # rax = &C[i][0]

    # Phase 2: for k = 0 to nk-1
    # k loop
    xorl    %esi, %esi         # k = 0 (esi is part of rsi)

.Lk_check:
    cmpq    %rsi, %r12
    jge     .Li_next

    # a = A[i][k] = *(A_i + k * 8)
    movq    %rsi, %rdx
    leaq    (%r8, %rdx, 8), %rdx  # rdx = &A[i][k]
    movsd   (%rdx), %xmm2          # xmm2 = A[i][k]

    # temp = alpha * a
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * A[i][k]
    # Broadcast to ymm for vector operations
    vbroadcastsd %xmm2, %ymm2     # ymm2 = temp broadcast

    # B[k][0] = B + k * nj * 8
    movq    %rsi, %rdx
    imulq   %r11, %rdx
    leaq    (%r15, %rdx, 8), %rdx  # rdx = &B[k][0]

    # C_i pointer is in rax
    # Now: for j = 0..nj-1: C[i][j] += temp * B[k][j]
    movq    %r11, %rcx         # rcx = nj (count)

    # Vector part: 4 at a time
    movq    %rcx, %rdx         # rdx = nj/4
    shrq    $2, %rdx

.Linner_vec_loop:
    testq   %rdx, %rdx
    je      .Linner_tail
    # Load B[k][j..j+3]
    vmovups (%r15), %ymm3      # Wait, r15 is B, but I need B[k] + offset
    # I need to track the current offset into B[k]. Let me use a separate pointer.
    # Let me redo: use rsi for B[k] current pointer, rax for C[i] current pointer
    # But rax and rsi are already set. Let me save and restore or use different regs.

    # Let me use: rsi = &B[k][current_j], rax = &C[i][current_j]
    # I already have rax = &C[i][0] and rdx = &B[k][0] from before.
    # Let me reassign: use r8 for B_k pointer (temporary), rax for C_i pointer
    # But r8 was used for A_i. A_i is no longer needed in inner loop.
    # So: r8 = &B[k][0], rax = &C[i][0]

    # Let me recompute r8 for B[k]:
    movq    %rsi, %r9
    imulq   %r11, %r9
    leaq    (%r15, %r9, 8), %r8  # r8 = &B[k][0]

    # Now rax = &C[i][0], r8 = &B[k][0]
    # Continue vector loop
    vmovups (%r8), %ymm3        # ymm3 = B[k][j..j+3]
    vmovups (%rax), %ymm4       # ymm4 = C[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3  # ymm3 = temp * B
    vaddpd  %ymm3, %ymm4, %ymm4  # ymm4 = C + temp*B
    vmovups %ymm4, (%rax)
    addq    $32, %rax
    addq    $32, %r8
    decq    %rdx
    jmp     .Linner_vec_loop

.Linner_tail:
    # Handle remaining nj % 4 elements
    movq    %r11, %rdx
    andq    $3, %rdx           # rdx = nj % 4

.Linner_tail_loop:
    testq   %rdx, %rdx
    je      .Linner_done
    # C[i][j] += temp * B[k][j]
    movsd   (%r8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3  # xmm3 = temp * B[k][j]
    addsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %r8
    decq    %rdx
    jmp     .Linner_tail_loop

.Linner_done:
    # Next k
    incq    %rsi
    jmp     .Lk_check

.Li_next:
    incq    %rbx
    jmp     .Li_check

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
