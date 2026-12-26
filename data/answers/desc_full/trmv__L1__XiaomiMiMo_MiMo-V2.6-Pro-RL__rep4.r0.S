# trmv:  y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]     for i = 0 .. n-1
#
# System V AMD64:  %rdi = n, %rsi = L, %rdx = x, %rcx = y
#
# Row i of the lower triangle contains i+1 usable entries, so the work per row
# is a dot product of length i+1.  The dot products are evaluated with a
# 4-lane AVX2 kernel (16 entries per unrolled step, four independent
# accumulators), followed by 4-wide steps and a scalar tail; the four
# accumulators are horizontally collapsed once per row.
#
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        leaq    (,%rdi,8), %r9          # r9 = 8*n = distance between two rows of L
        movq    %rsi, %r8               # r8 = &L[i][0] : base pointer of the row
        movq    $1, %r13                # r13 = i+1 : entries to use in the row

        .p2align 4
.Lrow:
        movq    %r8, %r11               # r11 = read pointer into the row of L
        movq    %rdx, %r12              # r12 = read pointer into x
        movq    %r13, %r10              # r10 = remaining entries of this row

        vxorpd  %ymm0, %ymm0, %ymm0     # four accumulators for the 16-wide block
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     # accumulator for the scalar tail

        cmpq    $16, %r10
        jb      .Lrest

        .p2align 4
.Lvec16:
        vmovupd  0(%r12), %ymm5         # x[j .. j+3]
        vmulpd   0(%r11), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm0, %ymm0

        vmovupd 32(%r12), %ymm5         # x[j+4 .. j+7]
        vmulpd  32(%r11), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%r12), %ymm5         # x[j+8 .. j+11]
        vmulpd  64(%r11), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%r12), %ymm5         # x[j+12 .. j+15]
        vmulpd  96(%r11), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $128, %r11              # advance within the row of L
        addq    $128, %r12              # advance within x
        subq    $16, %r10
        cmpq    $16, %r10
        jae     .Lvec16

.Lrest:
        cmpq    $4, %r10
        jb      .Ltail
.Lvec4:
        vmovupd  0(%r12), %ymm5
        vmulpd   0(%r11), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm0, %ymm0
        addq    $32, %r11
        addq    $32, %r12
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lvec4

.Ltail:
        testq   %r10, %r10
        jz      .Lreduce
.Lscalar:
        vmovsd  0(%r12), %xmm5          # one leftover entry at a time
        vmulsd  0(%r11), %xmm5, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        addq    $8, %r11
        addq    $8, %r12
        decq    %r10
        jnz     .Lscalar

.Lreduce:                               # horizontal reduction of all accumulators
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3]
        vunpckhpd %xmm0, %xmm0, %xmm1   # [a1+a3, ...]
        vaddsd  %xmm1, %xmm0, %xmm0     # sum of all vector lanes
        vaddsd  %xmm4, %xmm0, %xmm0     # plus the scalar tail
        vmovsd  %xmm0, (%rcx)           # y[i] = result

        addq    %r9, %r8                # next row of L
        addq    $8, %rcx                # next element of y
        addq    $1, %r13                # next row holds one entry more
        decq    %rdi                    # one row done
        jnz     .Lrow

        vzeroupper                      # avoid AVX/SSE transition penalties
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
