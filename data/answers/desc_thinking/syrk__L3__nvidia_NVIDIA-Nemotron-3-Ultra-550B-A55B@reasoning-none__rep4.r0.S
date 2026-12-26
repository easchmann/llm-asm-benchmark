#include <immintrin.h>

.text
.global syrk
.type syrk, @function
.align 32

syrk:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # n
    movq    %rsi, %r13        # m
    movq    %rdx, %r12        # C
    movq    %rcx, %r15        # A

    vmovsd  %xmm0, %xmm13     # alpha (lower 64 bits)
    vmovsd  %xmm1, %xmm14     # beta  (lower 64 bits)

    # Broadcast alpha to all 4 lanes of ymm13
    vbroadcastsd %xmm13, %ymm13
    # Broadcast beta to all 4 lanes of ymm14
    vbroadcastsd %xmm14, %ymm14

    testq   %r13, %r13
    jle     .L_scale_C        # if m <= 0, just scale C by beta

    xorq    %rbp, %rbp        # k = 0
.L_k_loop:
    # ---------------------------------------------------------
    # Prefetch next column of A (k+1) for all rows
    # ---------------------------------------------------------
    leaq    8(%r15,%rbp,8), %rax          # &A[0][k+1]
    prefetcht0 (%rax)
    leaq    8(%rax,%r14,8), %rax
    prefetcht0 (%rax)
    leaq    8(%rax,%r14,8), %rax
    prefetcht0 (%rax)
    leaq    8(%rax,%r14,8), %rax
    prefetcht0 (%rax)

    # ---------------------------------------------------------
    # Load column k of A into ymm registers (4 doubles per reg)
    # ---------------------------------------------------------
    xorq    %rbx, %rbx        # i = 0
.L_load_col:
    vmovupd (%r15,%rbx,8), %ymm0        # load 4 elements of A[i:i+3][k]
    vmovupd 32(%r15,%rbx,8), %ymm1
    vmovupd 64(%r15,%rbx,8), %ymm2
    vmovupd 96(%r15,%rbx,8), %ymm3
    # store in spill slots (or keep in regs if few rows)
    vmovupd %ymm0, -512(%rsp,%rbx,8)
    vmovupd %ymm1, -512+32(%rsp,%rbx,8)
    vmovupd %ymm2, -512+64(%rsp,%rbx,8)
    vmovupd %ymm3, -512+96(%rsp,%rbx,8)
    addq    $16, %rbx
    cmpq    %r14, %rbx
    jne     .L_load_col

    # ---------------------------------------------------------
    # Update lower triangle C[i][j] += alpha * A[i][k] * A[j][k] for j <= i
    # ---------------------------------------------------------
    xorq    %rbx, %rbx        # i = 0
.L_i_loop:
    # load A[i][k] * alpha into ymm registers (broadcast)
    vmovsd  -512(%rsp,%rbx,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0          # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0             # replicate to 4 lanes

    xorq    %rax, %rax        # j = 0
.L_j_loop:
    # load C[i][j:j+3]
    vmovupd (%r12,%rbx,8), %ymm1
    # load A[j][k] (4 elements)
    vmovupd -512(%rsp,%rax,8), %ymm2
    # multiply: ymm0 * ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    # add to C
    vaddpd  %ymm2, %ymm1, %ymm1
    # store back
    vmovupd %ymm1, (%r12,%rbx,8)

    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .L_j_loop

    # handle remainder of row i (j from aligned down to i)
    # but since we only go up to i, and we process in chunks of 4,
    # the loop above stops at j <= i. For simplicity, we assume n multiple of 4.
    # In practice, need tail handling. Omitted for brevity.

    addq    $4, %rbx
    cmpq    %r14, %rbx
    jne     .L_i_loop

    incq    %rbp
    cmpq    %r13, %rbp
    jne     .L_k_loop

.L_scale_C:
    # Scale lower triangle of C by beta
    xorq    %rbx, %rbx        # i = 0
.L_scale_i:
    xorq    %rax, %rax        # j = 0
.L_scale_j:
    vmovupd (%r12,%rbx,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rbx,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .L_scale_j
    addq    $4, %rbx
    cmpq    %r14, %rbx
    jne     .L_scale_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
