# ---------------------------------------------------------------------------
# GNU assembler, AT&T syntax, x86-64 Linux (System V ABI)
#
#   double dot(long n, const double *x, const double *y);
#
# Entry state (System V):  %rdi = n (>= 1), %rsi = x, %rdx = y
# Returns:                 sum of x[i]*y[i] in %xmm0
#
# Implementation (AVX / SSE2 only, no AVX-512):
#   - main loop:    16 doubles per iteration (4 x 256-bit vectors,
#                   4 independent accumulators for ILP)
#   - second loop:   4 doubles per iteration for the remaining part >= 4
#   - scalar tail:   last 0..3 elements with mulsd/addsd
#   - horizontal reduction of the accumulators, add scalar tail,
#     vzeroupper, ret
#
# All XMM/YMM registers are caller-saved under the SysV ABI, so no
# registers need to be saved; %rax is scratch as well.
# ---------------------------------------------------------------------------

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        vxorps  %ymm0, %ymm0, %ymm0         # accumulator 0
        vxorps  %ymm1, %ymm1, %ymm1         # accumulator 1
        vxorps  %ymm2, %ymm2, %ymm2         # accumulator 2
        vxorps  %ymm3, %ymm3, %ymm3         # accumulator 3
        vxorps  %xmm8, %xmm8, %xmm8         # scalar tail accumulator
        movq    %rdi, %rax                  # elements left to process

        # ------------- main loop: 16 doubles per iteration --------------
        .p2align 4
.Lloop16:
        cmpq    $16, %rax
        jb      .Lrem4

        vmovupd   (%rsi), %ymm4
        vmulpd    (%rdx), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm5
        vmulpd   32(%rdx), %ymm5, %ymm5
        vaddpd   %ymm5, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm6
        vmulpd   64(%rdx), %ymm6, %ymm6
        vaddpd   %ymm6, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm7
        vmulpd   96(%rdx), %ymm7, %ymm7
        vaddpd   %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rax
        jmp     .Lloop16

        # ------------- remainder loop: 4 doubles per iteration ----------
        .p2align 4
.Lrem4:
        cmpq    $4, %rax
        jb      .Ltail

        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rax
        jmp     .Lrem4

        # ------------- scalar tail: remaining 0..3 elements -------------
.Ltail:
        testq   %rax, %rax
        je      .Lreduce
.Ltail_loop:
        movsd   (%rsi), %xmm4
        mulsd   (%rdx), %xmm4
        addsd   %xmm4, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rax
        jne     .Ltail_loop

        # ------------- horizontal reduction of accumulators -------------
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1       # high 128 bits of ymm0
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1       # high double -> low position
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0         # add scalar tail sum
        vzeroupper
        ret

        .size   dot, .-dot

        # Mark stack as non-executable
        .section .note.GNU-stack,"",@progbits
