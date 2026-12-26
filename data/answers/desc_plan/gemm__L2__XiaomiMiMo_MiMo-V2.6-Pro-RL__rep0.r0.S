# gemm: C = alpha * A * B + beta * C
#
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major (element (i,j) is at
# i*cols + j).  C is both input and output.  ni, nj, nk >= 1 and the arrays do
# not overlap.
#
# System V AMD64:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# The column index j is the contiguous one (row-major), so the code vectorises
# over columns with 8-wide (ymm, 2 accumulators) and 4-wide (ymm, 1 accumulator)
# blocks, plus a scalar tail of at most 3 columns.  The k loop is the innermost
# loop so that every element is accumulated in the order m = 0 .. nk-1, exactly
# like a plain scalar reference implementation using mul + add (no FMA), and
# hence with the same IEEE rounding behaviour.  All element accesses are
# unaligned; no alignment is assumed.

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ymm0 = {alpha x4}, ymm1 = {beta x4}; lane 0 still holds the scalars.
        vbroadcastsd %xmm0, %ymm0
        vbroadcastsd %xmm1, %ymm1

        movq    %rdx, %rbx              # rbx = nk
        movq    %rsi, %r11              # r11 = nj*8 = byte stride of B/C rows
        shlq    $3, %r11

        # rdi = iLeft (ni), r8 = Arow, rcx = Crow, r9 = B (base)

        .p2align 4
.Lrow:
        movq    %r8, %r12               # ArowBase = A(i,0)
        movq    %r9, %r13               # Bblk = B(0,0) for this row's scan
        movq    %rcx, %r14              # Cblk = C(i,0)
        movq    %rsi, %r15              # colLeft = nj

        .p2align 4
.L8_test:
        cmpq    $8, %r15
        jb      .L4_test

        # ---- 8-wide block: m-loop accumulates 2 ymm vectors -----------------
        movq    %r12, %rax              # Aptr = A(i,0)
        movq    %r13, %r10              # Bptr = B(0,jj)
        movq    %rbx, %rdx              # mLeft = nk
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        .p2align 4
.L8_k:
        vbroadcastsd (%rax), %ymm4      # A(i,m) -> 4 lanes
        vmovupd (%r10), %ymm5           # B(m, jj+0 .. jj+3)
        vmovupd 32(%r10), %ymm6         # B(m, jj+4 .. jj+7)
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm5, %ymm2
        vaddpd  %ymm3, %ymm6, %ymm3
        addq    $8, %rax                # next A(i,m)
        addq    %r11, %r10              # next B(m,jj)
        decq    %rdx
        jnz     .L8_k

        # acc = alpha*acc + beta*C; then store
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd (%r14), %ymm5
        vmovupd 32(%r14), %ymm6
        vmulpd  %ymm1, %ymm5, %ymm5
        vmulpd  %ymm1, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm5, %ymm2
        vaddpd  %ymm3, %ymm6, %ymm3
        vmovupd %ymm2, (%r14)
        vmovupd %ymm3, 32(%r14)

        addq    $64, %r13               # next column block in B
        addq    $64, %r14               # next column block in C
        subq    $8, %r15
        jmp     .L8_test

        .p2align 4
.L4_test:
        cmpq    $4, %r15
        jb      .Ltail

        # ---- 4-wide block: one ymm accumulator -----------------------------
        movq    %r12, %rax
        movq    %r13, %r10
        movq    %rbx, %rdx
        vxorpd  %ymm2, %ymm2, %ymm2

        .p2align 4
.L4_k:
        vbroadcastsd (%rax), %ymm4
        vmovupd (%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm2
        addq    $8, %rax
        addq    %r11, %r10
        decq    %rdx
        jnz     .L4_k

        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd (%r14), %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm2
        vmovupd %ymm2, (%r14)

        addq    $32, %r13
        addq    $32, %r14
        subq    $4, %r15

        # ---- scalar tail: at most 3 columns --------------------------------
.Ltail:
        testq   %r15, %r15
        jz      .Lnext_row

        .p2align 4
.Ltail_col:
        movq    %r12, %rax
        movq    %r13, %r10
        movq    %rbx, %rdx
        vxorpd  %xmm2, %xmm2, %xmm2     # scalar accumulator

        .p2align 4
.Ltail_k:
        vmovsd  (%rax), %xmm4           # A(i,m)
        vmovsd  (%r10), %xmm5           # B(m,j)
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm2
        addq    $8, %rax
        addq    %r11, %r10
        decq    %rdx
        jnz     .Ltail_k

        vmulsd  %xmm0, %xmm2, %xmm2     # alpha (lane 0 still valid)
        vmovsd  (%r14), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5     # beta * C(i,j)
        vaddsd  %xmm2, %xmm5, %xmm2
        vmovsd  %xmm2, (%r14)

        addq    $8, %r13
        addq    $8, %r14
        decq    %r15
        jnz     .Ltail_col

        # ---- next row ------------------------------------------------------
.Lnext_row:
        leaq    (%r8,%rbx,8), %r8       # Arow += nk*8
        addq    %r11, %rcx              # Crow += nj*8
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
