# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = alpha * sum_k A[i][k] * B[k][j] + beta * C[i][j]
#
# Strategy: for each row i of C, compute the row in 4-wide vector chunks
# over j (accumulate over k), handling the nj % 4 remainder scalars.

    .text
    .globl gemm
    .type  gemm, @function
    .p2align 4
gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    # Stash alpha and beta on the stack so they can be broadcast
    # (uses only AVX1 memory-broadcast forms).
    vmovsd       %xmm0, (%rsp)              # alpha
    vmovsd       %xmm1, 8(%rsp)             # beta
    vbroadcastsd (%rsp), %ymm15              # ymm15 = alpha all lanes
    vbroadcastsd 8(%rsp), %ymm14             # ymm14 = beta all lanes

    movq  %rdi, %r10                         # rows remaining (i counter)
    movq  %rsi, %r11                         # nj
    movq  %rdx, %r12                         # nk
    movq  %rcx, %r14                         # current C row pointer
    movq  %r8,  %r13                         # current A row pointer
    movq  %r9,  %r15                         # B base pointer
    movq  %r11, %rbx
    shlq  $3, %rbx                           # B row stride in bytes (8*nj)

.Lrow_loop:
    xorl  %ecx, %ecx                         # byte offset j within row
    movq  %r11, %rdi
    shrq  $2, %rdi                           # number of 4-column vector chunks
    je    .Ltail

    .p2align 4
.Lj_loop:
    vxorpd %ymm1, %ymm1, %ymm1               # accumulator (4 doubles)
    movq   %r13, %rax                        # &A[i][k], k = 0
    movq   %r12, %rsi                        # k counter
    leaq   (%r15,%rcx,1), %rbp               # &B[k][j]
    .p2align 4
.Lk_loop:
    vbroadcastsd (%rax), %ymm4               # A[i][k] in all lanes
    vmovupd (%rbp), %ymm0                    # B[k][j .. j+3]
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    %rbx, %rbp                       # next B row: + 8*nj
    addq    $8, %rax                         # next A element
    decq    %rsi
    jne     .Lk_loop

    vmulpd  %ymm15, %ymm1, %ymm1             # alpha * A_row . B_col
    vmovupd (%r14,%rcx,1), %ymm2             # C[i][j .. j+3]
    vmulpd  %ymm14, %ymm2, %ymm2             # beta * C
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rcx,1)
    addq    $32, %rcx
    decq    %rdi
    jne     .Lj_loop

.Ltail:
    movq  %r11, %rdx
    andq  $3, %rdx                           # nj % 4 scalar columns left
    je    .Lrow_end

    .p2align 4
.Ls_j_loop:
    vxorpd %xmm3, %xmm3, %xmm3               # scalar accumulator
    movq   %r13, %rax
    movq   %r12, %rsi
    leaq   (%r15,%rcx,1), %rbp
    .p2align 4
.Ls_k_loop:
    vmovsd  (%rax), %xmm4                    # A[i][k]
    vmovsd  (%rbp), %xmm5                    # B[k][j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    addq    %rbx, %rbp                       # next B row: + 8*nj
    addq    $8, %rax
    decq    %rsi
    jne     .Ls_k_loop

    vmulsd  %xmm15, %xmm3, %xmm3             # alpha * dot
    vmovsd  (%r14,%rcx,1), %xmm5             # C[i][j]
    vmulsd  %xmm14, %xmm5, %xmm5             # beta * C
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rcx,1)
    addq    $8, %rcx
    decq    %rdx
    jne     .Ls_j_loop

.Lrow_end:
    leaq  (%r13,%r12,8), %r13                # advance A row pointer by 8*nk
    addq  %rbx, %r14                         # advance C row pointer by 8*nj
    decq  %r10
    jne   .Lrow_loop

    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size gemm, .-gemm
