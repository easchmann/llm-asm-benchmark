# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
#   computes:  tmp = A * x;   y = A^T * tmp
#
#   A   : m x n, row-major, element (i,j) at A[i*n+j]      (rdx)
#   x   : n doubles                                        (rcx)
#   y   : n doubles, output, contents undefined on entry   (r8)
#   tmp : m doubles, scratch                               (r9)
#
# GNU as (AT&T syntax), x86-64 System V, Linux.
# Uses only plain AVX instructions (no AVX2-only encodings such as the
# memory form of vbroadcastsd, no AVX-512, no FMA3), fully unaligned-safe,
# calls no other function.
# ---------------------------------------------------------------------------

        .text
        .globl  atax
        .type   atax, @function
        .p2align 5
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- stash arguments in callee-saved registers ----
        movq    %rdi, %r13              # r13 = m
        movq    %rsi, %r14              # r14 = n
        movq    %rsi, %r15
        shlq    $3, %r15                # r15 = 8*n : row stride of A in bytes
        movq    %rdx, %rbx              # rbx = A row cursor (phase 1)
        movq    %rcx, %r12              # r12 = x
        movq    %r9,  %r10              # r10 = tmp write cursor (phase 1)
        movq    %r14, %r11
        andq    $-4, %r11               # r11 = n4 = n - (n mod 4)

# ===========================================================================
# phase 1:  tmp[i] = sum_j A[i,j] * x[j]        (per-row dot product)
# ===========================================================================
        movq    %r13, %rcx              # rows remaining
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0 (all 4 lanes)
        xorl    %eax, %eax              # j = 0
.Lp1_vec:                               # 4 doubles per iteration
        cmpq    %r11, %rax
        jae     .Lp1_tail
        vmovupd (%rbx,%rax,8), %ymm1    # A[i][j .. j+3]
        vmovupd (%r12,%rax,8), %ymm2    # x[j .. j+3]
        vmulpd  %ymm2, %ymm1, %ymm1     # A*x componentwise
        vaddpd  %ymm1, %ymm0, %ymm0     # acc += products
        addq    $4, %rax
        jmp     .Lp1_vec

.Lp1_tail:                              # remaining (n mod 4) elements
        cmpq    %r14, %rax
        jae     .Lp1_fold
.Lp1_tloop:
        vmovsd  (%rbx,%rax,8), %xmm1    # A[i][j]
        vmulsd  (%r12,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # into acc lane 0
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lp1_tloop

.Lp1_fold:                              # acc = [p0 p1 | p2 p3] -> total
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [p2, p3]
        vaddpd  %xmm1, %xmm0, %xmm1     # xmm1 = [p0+p2, p1+p3]
        vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = [q1, q1]
        vaddsd  %xmm2, %xmm1, %xmm1     # lane0 = q0 + q1 = grand total
        vmovsd  %xmm1, (%r10)           # tmp[i] = total
        addq    $8, %r10
        addq    %r15, %rbx              # next row of A
        decq    %rcx
        jnz     .Lp1_row

# ===========================================================================
# phase 2:  y = A^T * tmp,  computed as  y = 0; then for each row i:
#           y[j] += A[i,j] * tmp[i].  Streams A and y sequentially and
#           keeps tmp[i] replicated in all 4 lanes of a register.
# ===========================================================================
        vxorpd  %ymm1, %ymm1, %ymm1     # zero pattern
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
        vmovsd  %xmm1, (%r8,%rax,8)
        incq    %rax
        jmp     .Lp2_zt

.Lp2_init:
        movq    %rdx, %rbx              # rbx = A row cursor (restart from base)
        movq    %r9,  %r10              # r10 = tmp read cursor
        movq    %r13, %rcx              # rows remaining
.Lp2_row:
        vmovsd  (%r10), %xmm2           # t = tmp[i]
        vmovddup %xmm2, %xmm2           # xmm2 = [t, t]
        vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = [t, t, t, t] (AVX1)
        xorl    %eax, %eax              # j = 0
.Lp2_vec:                               # 4 doubles per iteration
        cmpq    %r11, %rax
        jae     .Lp2_t2
        vmovupd (%r8,%rax,8),  %ymm3    # y[j .. j+3]
        vmovupd (%rbx,%rax,8), %ymm4    # A[i][j .. j+3]
        vmulpd  %ymm2, %ymm4, %ymm4     # scale the A row by tmp[i]
        vaddpd  %ymm4, %ymm3, %ymm3     # y += A*tmp[i]
        vmovupd %ymm3, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_vec

.Lp2_t2:                                # remaining (n mod 4) elements
        cmpq    %r14, %rax
        jae     .Lp2_next
.Lp2_tl:
        vmovsd  (%rbx,%rax,8), %xmm3    # A[i][j]
        vmulsd  (%r10), %xmm3, %xmm3    # * tmp[i]
        vaddsd  (%r8,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax,8)
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lp2_tl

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
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
