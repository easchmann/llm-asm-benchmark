# ---------------------------------------------------------------------------
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   C = alpha * A * A^T + beta * C   on the lower triangle of C (j <= i),
#   entries with j > i are left unchanged.  C: n x n, A: n x m, row-major,
#   C and A do not overlap, n >= 1, m >= 1.
#
# System V AMD64 (Linux):
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
# ---------------------------------------------------------------------------

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Stash the arguments in registers that survive the inner loops.
        movq    %rsi, %r8               # r8  = m   (A row stride / k range)
        movq    %rdi, %r9               # r9  = n   (C row stride)
        movq    %rdx, %r11              # r11 = base of C
        movq    %rcx, %r10              # r10 = base of A
                                        # xmm0 = alpha, xmm1 = beta (never clobbered)
        xorl    %ebx, %ebx              # i = 0

        .p2align 4
.Louter:                                # ---------- for each row i of C ----------
        # r14 = &A[i][0] = A + i*m
        movq    %rbx, %rax
        imulq   %r8, %rax
        leaq    (%r10,%rax,8), %r14

        # r15 = &C[i][0] = C + i*n
        movq    %rbx, %rax
        imulq   %r9, %rax
        leaq    (%r11,%rax,8), %r15

        xorl    %r12d, %r12d            # j = 0
        movq    %r10, %r13              # r13 = &A[0][0] (row j of A)

        .p2align 4
.Ljloop:                                # ---------- for j = 0 .. i ----------
        # dot = sum_k A[i][k] * A[j][k]
        movq    %r14, %rax              # rax -> A[i][k]
        movq    %r13, %rcx              # rcx -> A[j][k]
        movq    %r8,  %rdx              # rdx = m (elements remaining)

        vxorpd  %ymm2, %ymm2, %ymm2     # 4-lane vector accumulator
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator for the tail
        cmpq    $4, %rdx
        jb      .LdotTail

        .p2align 4
.Ldot4:                                 # 4 doubles per iteration
        vmovupd (%rax), %ymm3
        vmulpd  (%rcx), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rdx
        cmpq    $4, %rdx
        jnb     .Ldot4

.LdotTail:                              # scalar epilogue: m % 4 elements
        testq   %rdx, %rdx
        jz      .LdotReduce
.Ltail1:
        vmovsd  (%rax), %xmm3
        vmulsd  (%rcx), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5
        addq    $8, %rax
        addq    $8, %rcx
        subq    $1, %rdx
        jnz     .Ltail1

.LdotReduce:                            # horizontal sum of the 4 lanes + tail
        vextractf128 $1, %ymm2, %xmm4   # xmm4 = {d2, d3}
        vaddpd  %xmm4, %xmm2, %xmm2     # xmm2 = {d0+d2, d1+d3}
        vpermilpd $1, %xmm2, %xmm4      # swap lanes
        vaddsd  %xmm4, %xmm2, %xmm2     # xmm2[63:0] = dot
        vaddsd  %xmm5, %xmm2, %xmm2     # add tail products

        # C[i][j] = alpha*dot + beta*C[i][j]
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
        vmovsd  (%r15), %xmm3           # C[i][j]
        vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r15)           # store result (j <= i only)

        addq    $8, %r15                # next column within row i of C
        leaq    (%r13,%r8,8), %r13      # next row of A (j + 1)
        incq    %r12
        cmpq    %rbx, %r12
        jle     .Ljloop                 # while j <= i (diagonal included)

        incq    %rbx
        cmpq    %r9, %rbx
        jl      .Louter                 # while i < n

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
