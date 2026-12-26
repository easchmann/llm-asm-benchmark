# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
#   y = A^T * (A * x)
#
#   A   : m x n, row major, A[i*n + j]   (rdx)
#   x   : n doubles                       (rcx)
#   y   : n doubles, output               (r8)
#   tmp : m doubles, scratch              (r9)
#
# Two phases:
#   1) tmp[i] = sum_j A[i*n+j] * x[j]          (row dot products, vectorized)
#   2) y[j]   = sum_i A[i*n+j] * tmp[i]        (y is zeroed, then each row of
#                                               A contributes y += A[i,*]*tmp[i])
#
# GNU as, AT&T syntax, System V AMD64, no external calls.
# AVX/AVX2 only (no AVX-512, no FMA3 dependency), unaligned accesses,
# scalar tails for n % 4 elements.
# ---------------------------------------------------------------------------

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- keep arguments in callee-saved registers ----
        movq    %rdi, %r13              # r13 = m
        movq    %rsi, %r14              # r14 = n
        movq    %rsi, %r15
        shlq    $3, %r15                # r15 = n*8 : A row stride in bytes

        movq    %rdx, %rbx              # rbx = A row cursor (phase 1)
        movq    %rcx, %r12              # r12 = x base
        movq    %r9,  %rbp              # rbp = tmp base
        movq    %r9,  %r10              # r10 = tmp write cursor (phase 1)
        #        r8 = y base, rdx = A base (left untouched for later)

        movq    %r14, %r11
        andq    $-4, %r11               # r11 = n4 = n - (n mod 4), constant

# ===========================================================================
# Phase 1:  tmp[i] = sum_j A[i*n+j] * x[j],   for i = 0 .. m-1
# ===========================================================================
        movq    %r13, %rcx              # row countdown
        .p2align 4
.Lp1_row:
        vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0 (VEX xor clears all of ymm0)
        xorl    %eax, %eax              # j = 0

.Lp1_vec:                               # 4 doubles per iteration
        cmpq    %r11, %rax
        jae     .Lp1_tail
        vmovupd (%rbx,%rax,8), %ymm1    # A[i*n+j .. j+3]
        vmovupd (%r12,%rax,8), %ymm2    # x[j .. j+3]
        vmulpd  %ymm2, %ymm1, %ymm1     # A * x componentwise
        vaddpd  %ymm1, %ymm0, %ymm0     # acc += A*x
        addq    $4, %rax
        jmp     .Lp1_vec

.Lp1_tail:                              # remaining (n mod 4) elements, scalar
        cmpq    %r14, %rax
        jae     .Lp1_reduce
.Lp1_tloop:
        vmovsd  (%rbx,%rax,8), %xmm1
        vmulsd  (%r12,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lp1_tloop

.Lp1_reduce:                            # horizontal sum of the 4 lanes
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = high two partial sums
        vaddpd  %xmm1, %xmm0, %xmm0     # pair them up
        vhaddpd %xmm0, %xmm0, %xmm0     # lane 0 = grand total
        vmovsd  %xmm0, (%r10)           # tmp[i] = total
        addq    $8, %r10

        addq    %r15, %rbx              # advance to next row of A
        decq    %rcx
        jnz     .Lp1_row

# ===========================================================================
# Phase 2:  y = A^T * tmp
#   Zero y first, then for each row i:  y[j] += A[i*n+j] * tmp[i].
#   Row-wise update: streams A and y sequentially, broadcasts tmp[i].
# ===========================================================================
        vxorpd  %xmm1, %xmm1, %xmm1     # zero register for clearing y
        xorl    %eax, %eax

.Lp2_zv:                                # y[0 .. n4-1] = 0 (vectors)
        cmpq    %r11, %rax
        jae     .Lp2_zt
        vmovupd %ymm1, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_zv

.Lp2_zt:                                # y[n4 .. n-1] = 0 (scalar)
        cmpq    %r14, %rax
        jae     .Lp2_init
.Lp2_zloop:
        vmovsd  %xmm1, (%r8,%rax,8)
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lp2_zloop

.Lp2_init:
        movq    %rdx, %rbx              # rbx = A row cursor (restart from A)
        movq    %rbp, %r10              # r10 = tmp read cursor
        movq    %r13, %rcx              # row countdown

        .p2align 4
.Lp2_row:
        vbroadcastsd (%r10), %ymm1      # ymm1 = tmp[i] in all 4 lanes
        xorl    %eax, %eax              # j = 0

.Lp2_vec:                               # 4 doubles per iteration
        cmpq    %r11, %rax
        jae     .Lp2_tail
        vmovupd (%r8,%rax,8),  %ymm2    # y[j .. j+3]
        vmovupd (%rbx,%rax,8), %ymm3    # A[i*n+j .. j+3]
        vmulpd  %ymm1, %ymm3, %ymm3     # A row scaled by tmp[i]
        vaddpd  %ymm3, %ymm2, %ymm2     # y += A * tmp[i]
        vmovupd %ymm2, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_vec

.Lp2_tail:                              # remaining (n mod 4) elements, scalar
        cmpq    %r14, %rax
        jae     .Lp2_next
.Lp2_tloop:
        vmovsd  (%rbx,%rax,8), %xmm2
        vmulsd  (%r10), %xmm2, %xmm2
        vaddsd  (%r8,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rax,8)
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lp2_tloop

.Lp2_next:
        addq    $8, %r10                # next tmp element
        addq    %r15, %rbx              # next row of A
        decq    %rcx
        jnz     .Lp2_row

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
