# x86-64 assembly implementation of: void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]   for i = 0..n-1
#
# System V AMD64 ABI:
#   int64 n   -> rdi
#   L         -> rsi
#   x         -> rdx
#   y         -> rcx

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               # stack alignment (total push = 6*8 = 48, so we need 8 more to stay 16-aligned; adjust below)

        movq    %rdi, %r12              # r12 = n
        movq    %rsi, %r13              # r13 = L
        movq    %rdx, %r14              # r14 = x
        movq    %rcx, %r15              # r15 = y

        testq   %r12, %r12
        jle     .Ldone

        # Base for x (broadcast start). Note: L arrays are row-major.
        xorq    %rbx, %rbx              # rbx = i (row index)

.Lrow:
        # Compute row pointer: r8 = &L[i*n]   (L + i*n*8)
        movq    %rbx, %rax
        imulq   %r12, %rax              # rax = i*n
        leaq    (%r13, %rax, 8), %rsi   # rsi = &L[i*n]

        # Compute number of columns used in this row: m = i+1
        leaq    1(%rbx), %r8            # r8 = m = i+1

        # We compute dot product of row (length m) with x[0..m-1]
        # Unrolled/vectorized using AVX (256-bit = 4 doubles) and SSE2 tails.

        # acc0, acc1 hold partial sums (AVX ymm) and xmm for tail.
        vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 4 doubles accum
        vpxor   %ymm1, %ymm1, %ymm1     # ymm1 = 4 doubles accum

        movq    %r8, %r9                # r9 = m (remaining count)

        # If we are at least 8 elements, use two 4-wide accumulators
        cmpq    $8, %r9
        jb      .Lsmall_tail

        movq    %r9, %r10
        andq    $-8, %r10               # r10 = number of elements for 2x4 loop (multiple of 8)
        subq    %r10, %r9               # remainder after vector loop

        xorq    %r11, %r11              # r11 = k offset (in elements, will times 8)
.Lvec8:
        vmovupd (%rsi, %r11, 8), %ymm2  # L[row][k..k+3]
        vmovupd (%r14, %r11, 8), %ymm3  # x[k..k+3]
        vmulpd  %ymm2, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi, %r11, 8), %ymm2
        vmovupd 32(%r14, %r11, 8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        addq    $8, %r11
        cmpq    %r10, %r11
        jb      .Lvec8

        # Combine ymm0 and ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        # Now handle remainder with 4-wide and 1-wide
        cmpq    $4, %r9
        jb      .Ltail1

        vmovupd (%rsi, %r11, 8), %ymm2
        vmovupd (%r14, %r11, 8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %r11
        subq    $4, %r9

.Ltail1:
        cmpq    $0, %r9
        jle     .Lreduce

        vpxor   %xmm2, %xmm2, %xmm2
.Ltail_loop:
        vmovsd  (%rsi, %r11, 8), %xmm3   # L element
        vmovsd  (%r14, %r11, 8), %xmm4   # x element
        vmulsd  %xmm3, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        addq    $1, %r11
        subq    $1, %r9
        jg      .Ltail_loop

        # Merge xmm2 into ymm0 (as an extra double); simply add to stack then extract is costly.
        # Instead: extract lanes from ymm0 and add xmm2.
        jmp     .Lreduce_with_xmm

.Lsmall_tail:
        # m < 8: just do scalar or 4-wide
        testq   %r9, %r9
        jle     .Lwrite_zero_row         # Actually m >= 1 always due to row = i, but guard

        movq    %r9, %r11
        xorq    %r10, %r10               # offset

        # If m >= 4 use one 4-wide
        cmpq    $4, %r9
        jb      .Lsmall_scalar
        andq    $-4, %r11               # but we only have r9 as count...
        # Redo a bit: simpler path below.

        # Fallthrough - do scalar only (m can be large but this path is rare and correctness first)
        # Reset and process scalar.
        vpxor   %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
        movq    %r8, %r9                # r9 = m

.Lsmall_scalar:
        vpxor   %xmm2, %xmm2, %xmm2
.Lsmall_loop:
        vmovsd  (%rsi, %r10, 8), %xmm3
        vmovsd  (%r14, %r10, 8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        addq    $1, %r10
        subq    $1, %r9
        jg      .Lsmall_loop

        vmovsd  %xmm2, (%r15, %rbx, 8)
        # Increment i and loop
        addq    $1, %rbx
        cmpq    %r12, %rbx
        jb      .Lrow
        jmp     .Ldone

.Lreduce:
        # Horizontal reduction of ymm0 to xmm0, then store
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpcklpd %xmm0, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15, %rbx, 8)

        addq    $1, %rbx
        cmpq    %r12, %rbx
        jb      .Lrow
        jmp     .Ldone

.Lreduce_with_xmm:
        # reduce ymm0 to xmm0, add xmm2 remaining scalar tail
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpcklpd %xmm0, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15, %rbx, 8)

        addq    $1, %rbx
        cmpq    %r12, %rbx
        jb      .Lrow
        jmp     .Ldone

.Lwrite_zero_row:
        # Should not be hit but for safety store 0
        vpxor   %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15, %rbx, 8)
        addq    $1, %rbx
        cmpq    %r12, %rbx
        jb      .Lrow

.Ldone:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        vzeroupper
        ret

        .size   trmv, .-trmv
