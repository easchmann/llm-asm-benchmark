# trmv:  y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]     for i = 0 .. n-1
#
# System V AMD64:  %rdi = n, %rsi = L, %rdx = x, %rcx = y
#
# Row i of the lower triangle contains i+1 usable entries, so the work per row
# is a dot product of length i+1.  The dot products are evaluated with a 4-lane
# AVX2 kernel (16 entries per unrolled step, four independent accumulators),
# followed by 4-wide steps and a scalar tail; the accumulators are
# horizontally collapsed once per row.
#
# Register use (only caller-saved registers are touched, so no saving/
# restoring is needed and there are no calls):
#   %rdi = rows left            %r8  = 8*n (row stride of L)
#   %rsi = &L[i][0]             %r9  = i+1 (length of the current row)
#   %rdx = x (base pointer)     %rax = entries left in the current row
#   %rcx = y (output pointer)   %r10 = read pointer into the row of L
#                               %r11 = read pointer into x
#
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        leaq    (,%rdi,8), %r8          # r8 = 8*n = distance between two rows of L
        movq    $1, %r9                 # r9 = i+1 : entries to use in the row

        .p2align 4
.Lrow:
        movq    %rsi, %r10              # r10 = read pointer into the row of L
        movq    %rdx, %r11              # r11 = read pointer into x
        movq    %r9, %rax               # rax = remaining entries of this row

        vxorpd  %ymm0, %ymm0, %ymm0     # four accumulators for the 16-wide block
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     # accumulator for the scalar tail

        cmpq    $16, %rax
        jb      .Lrest

        .p2align 4
.Lvec16:
        vmovupd  0(%r11), %ymm5         # x[j .. j+3]
        vmulpd   0(%r10), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm0, %ymm0

        vmovupd 32(%r11), %ymm5         # x[j+4 .. j+7]
        vmulpd  32(%r10), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm1, %ymm1

        vmovupd 64(%r11), %ymm5         # x[j+8 .. j+11]
        vmulpd  64(%r10), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm2, %ymm2

        vmovupd 96(%r11), %ymm5         # x[j+12 .. j+15]
        vmulpd  96(%r10), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm3, %ymm3

        addq    $128, %r10              # advance within the row of L
        addq    $128, %r11              # advance within x
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lvec16

.Lrest:
        cmpq    $4, %rax
        jb      .Ltail
.Lvec4:
        vmovupd  0(%r11), %ymm5
        vmulpd   0(%r10), %ymm5, %ymm6
        vaddpd   %ymm6, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lvec4

.Ltail:
        testq   %rax, %rax
        jz      .Lreduce
.Lscalar:
        vmovsd  0(%r11), %xmm5          # one leftover entry at a time
        vmulsd  0(%r10), %xmm5, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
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

        addq    %r8, %rsi               # next row of L
        addq    $8, %rcx                # next element of y
        addq    $1, %r9                 # next row holds one entry more
        decq    %rdi                    # one row done
        jnz     .Lrow

        vzeroupper                      # avoid AVX/SSE transition penalties
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
