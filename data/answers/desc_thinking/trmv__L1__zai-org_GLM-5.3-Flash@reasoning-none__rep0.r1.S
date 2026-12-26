#
# trmv - y[i] = sum_{j=0..i} L[i][j] * x[j]   for i = 0..n-1
#        L: n x n row-major, only the lower triangle incl. diagonal (j <= i)
#        is valid; entries above the diagonal are ignored (never read).
#
# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
#
# Row i has e = i+1 elements.  Dot product of L[i][0..e-1] with x[0..e-1]:
#   * 16-element blocks : 4 independent 256-bit accumulators (ymm0..ymm3)
#   * 4-element blocks  : one full ymm (4 doubles) per block -> ymm7
#   * scalar tail       : 0..3 elements -> scalar accumulator xmm5
#   * horizontal reduction of all accumulator lanes + tail
#
# Every processed chunk begins at an element index divisible by 4, so lane k
# of each 256-bit accumulator only ever holds elements with index = k (mod 4).
# The reduction therefore just adds every lane of every accumulator (and the
# scalar tail) into the grand total exactly once.
#

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        push    %r12                    # callee-saved register we use
        mov     %rdx, %r12              # r12 = base of x

        mov     %rdi, %r8
        shl     $3, %r8                 # r8 = row stride of L in bytes = 8*n

        xor     %r9, %r9                # r9 = i (row index)

        .p2align 4, 0x90
.Lrow_loop:
        mov     %r9, %r10
        inc     %r10                    # r10 = e = i+1 (elements in this row)
        mov     %r10, %r11
        shr     $4, %r11                # r11 = e >> 4  (# of 16-element blocks)
        and     $15, %r10               # r10 = e & 15  (leftover elements)

        vxorpd  %ymm0, %ymm0, %ymm0     # accumulators for the 16-blocks
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm7, %ymm7, %ymm7     # accumulator for 4-element blocks
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator for the tail

        mov     %rsi, %rax              # rax = &L[i][0]
        mov     %r12, %rdx              # rdx = &x[0]

        test    %r11, %r11
        jz      .Lrem4

        .p2align 4, 0x90
.Lvec16:
        vmovupd (%rax), %ymm4
        vmovupd (%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rax), %ymm4
        vmovupd 32(%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rax), %ymm4
        vmovupd 64(%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rax), %ymm4
        vmovupd 96(%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        add     $128, %rax
        add     $128, %rdx
        dec     %r11
        jnz     .Lvec16

.Lrem4:
        mov     %r10, %r11
        shr     $2, %r11                # number of remaining 4-element blocks
        and     $3, %r10                # number of remaining scalars (0..3)
        test    %r11, %r11
        jz      .Ltail

        .p2align 4, 0x90
.Lvec4:
        vmovupd (%rax), %ymm4           # 4 doubles = 32 bytes = one full ymm
        vmovupd (%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm7, %ymm7     # lane k gets element at pos = k (mod 4)
        add     $32, %rax
        add     $32, %rdx
        dec     %r11
        jnz     .Lvec4

.Ltail:
        test    %r10, %r10
        jz      .Lhsum

.Ltail_loop:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5     # scalar total of the tail (upper lane 0)
        add     $8, %rax
        add     $8, %rdx
        dec     %r10
        jnz     .Ltail_loop

.Lhsum:
        # fold everything into one scalar:
        # lane k of ymm0..ymm3 and of ymm7 all hold "index = k (mod 4)" groups
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm7, %ymm0, %ymm0     # 4-block contributions (all 4 lanes)
        vaddpd          %ymm2, %ymm0, %ymm0     # ymm0 lane k = group sum k
        vextractf128    $0x1, %ymm0, %xmm1      # xmm1 = {group2, group3}
        vaddpd          %xmm5, %xmm0, %xmm0     # add scalar tail into group0
        vaddpd          %xmm1, %xmm0, %xmm0     # lane0 = g0+g2, lane1 = g1+g3
        vhaddpd         %xmm0, %xmm0, %xmm0     # both lanes = grand total

        vmovsd  %xmm0, (%rcx)           # y[i] = result
        add     $8, %rcx

        add     %r8, %rsi               # advance to next row of L
        inc     %r9
        cmp     %rdi, %r9
        jb      .Lrow_loop

        vzeroupper
        pop     %r12
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
