#  void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
#  computes   tmp = A * x     (length m)
#             y   = A^T * tmp (length n)
#
#  A is stored row-major: A[i*n + j].
#  GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#  Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
#
# Register usage:
#   rdi  : row counter (m)
#   rsi  : sliding pointer (A row / y) inside the loops
#   rdx  : inner loop counter / sliding A pointer
#   r8   : y  base        (kept for the whole function)
#   r9   : tmp base       (kept for the whole function)
#   r10  : sliding x pointer
#   r11  : sliding tmp pointer
#   rax  : sliding A row pointer
#   rbx  : A  base
#   rbp  : row stride in bytes (n*8)
#   r12  : m
#   r13  : n>>2 (number of full 4-wide groups)
#   r14  : n&3  (scalar tail count)
#   r15  : x  base

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # m
        movq    %rsi, %r13              # n
        movq    %rdx, %rbx              # A
        movq    %rcx, %r15              # x
        # r8 = y, r9 = tmp

        leaq    0(,%r13,8), %rbp        # row stride in bytes = n*8
        movq    %r13, %r14
        andq    $3, %r14                # r14 = n & 3   (scalar tail count)
        shrq    $2, %r13                # r13 = n >> 2  (count of 4-wide groups)

        # ====================================================================
        #  tmp[i] = sum_j A[i*n+j] * x[j]          for i = 0 .. m-1
        # ====================================================================
        movq    %rbx, %rax              # &A[i*n]
        movq    %r9,  %r11              # &tmp[i]
        movq    %r12, %rdi              # row counter

.Latax_r1:
        vxorpd  %ymm0, %ymm0, %ymm0     # 4 accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rax, %rsi              # &A[i*n] + vector offset
        movq    %r15, %r10              # &x[0]   + vector offset
        movq    %r13, %rdx              # remaining 4-wide groups

        cmpq    $4, %rdx
        jb      .Latax_r1_rem
        .p2align 4
.Latax_r1_unroll:                       # 16 doubles per iteration
        vmovupd (%rsi),         %ymm4
        vmovupd 32(%rsi),       %ymm5
        vmovupd 64(%rsi),       %ymm6
        vmovupd 96(%rsi),       %ymm7
        vmulpd  (%r10),         %ymm4, %ymm4
        vmulpd  32(%r10),       %ymm5, %ymm5
        vmulpd  64(%r10),       %ymm6, %ymm6
        vmulpd  96(%r10),       %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %r10
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Latax_r1_unroll

.Latax_r1_rem:
        testq   %rdx, %rdx
        jz      .Latax_r1_red
.Latax_r1_rem_loop:                     # leftover groups of 4
        vmovupd (%rsi),         %ymm4
        vmulpd  (%r10),         %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %r10
        decq    %rdx
        jnz     .Latax_r1_rem_loop

.Latax_r1_red:                          # horizontal reduction
        vaddpd      %ymm1, %ymm0, %ymm0
        vaddpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0 # low lane = full sum

        movq    %r14, %rdx              # n & 3 scalar tail
        testq   %rdx, %rdx
        jz      .Latax_r1_store
.Latax_r1_tail:                         # rsi / r10 already point past vectors
        vmovsd  (%rsi), %xmm2
        vmulsd  (%r10), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %r10
        decq    %rdx
        jnz     .Latax_r1_tail

.Latax_r1_store:
        vmovsd  %xmm0, (%r11)           # tmp[i] = sum

        addq    $8,   %r11
        addq    %rbp, %rax
        decq    %rdi
        jnz     .Latax_r1

        # ====================================================================
        #  clear y
        # ====================================================================
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8, %rsi
        movq    %r13, %rdx
        testq   %rdx, %rdx
        jz      .Latax_zero_tail
.Latax_zero_vec:
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jnz     .Latax_zero_vec
.Latax_zero_tail:
        movq    %r14, %rdx
        testq   %rdx, %rdx
        jz      .Latax_start_r2
.Latax_zero_tloop:
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jnz     .Latax_zero_tloop

        # ====================================================================
        #  y[j] += A[i*n+j] * tmp[i]   for every row i
        # ====================================================================
.Latax_start_r2:
        movq    %rbx, %rax              # &A[i*n]
        movq    %r9,  %r11              # &tmp[i]
        movq    %r12, %rdi              # row counter

.Latax_r2:
        vbroadcastsd (%r11), %ymm4      # ymm4 = tmp[i] (all lanes)

        movq    %rax, %rdx              # &A[i*n] + vector offset
        movq    %r8,  %rsi              # &y[0]   + vector offset
        movq    %r13, %rcx              # remaining 4-wide groups

        cmpq    $4, %rcx
        jb      .Latax_r2_rem
        .p2align 4
.Latax_r2_unroll:                       # 16 doubles per iteration
        vmovupd (%rsi),         %ymm0
        vmovupd 32(%rsi),       %ymm1
        vmovupd 64(%rsi),       %ymm2
        vmovupd 96(%rsi),       %ymm3
        vmulpd  (%rdx),         %ymm4, %ymm8
        vmulpd  32(%rdx),       %ymm4, %ymm9
        vmulpd  64(%rdx),       %ymm4, %ymm10
        vmulpd  96(%rdx),       %ymm4, %ymm11
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        addq    $128, %rdx
        addq    $128, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Latax_r2_unroll

.Latax_r2_rem:
        testq   %rcx, %rcx
        jz      .Latax_r2_vec_done
.Latax_r2_rem_loop:
        vmovupd (%rsi),         %ymm0
        vmulpd  (%rdx),         %ymm4, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rdx
        addq    $32, %rsi
        decq    %rcx
        jnz     .Latax_r2_rem_loop

.Latax_r2_vec_done:
        movq    %r14, %rcx              # scalar tail (n & 3)
        testq   %rcx, %rcx
        jz      .Latax_r2_done
.Latax_r2_tail:
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1     # A[i*n+j] * tmp[i]
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rcx
        jnz     .Latax_r2_tail

.Latax_r2_done:
        addq    %rbp, %rax
        addq    $8,   %r11
        decq    %rdi
        jnz     .Latax_r2

        # ====================================================================
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
