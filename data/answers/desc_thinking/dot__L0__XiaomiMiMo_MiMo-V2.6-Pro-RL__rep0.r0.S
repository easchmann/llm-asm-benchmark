# double dot(long n, const double *x, const double *y);
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#   %rdi = n (>= 1), %rsi = x, %rdx = y ; result returned in %xmm0
#
# Strategy:
#   * 4 x 256-bit accumulators processing 16 doubles per iteration (AVX/AVX2),
#     unaligned loads so no alignment assumptions are made.
#   * remainder handled with 4-wide vector iterations and, if needed,
#     a scalar tail.
#   * final horizontal reduction of the partial sums.
#   * no function calls, no AVX-512.

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8      # scalar tail accumulator

        movq    %rdi, %rcx               # rcx = number of elements left
        cmpq    $16, %rcx
        jb      .L_remainder

        movq    %rcx, %rax
        shrq    $4, %rax                 # rax = # of 16-element blocks
        andq    $15, %rcx                # rcx = leftover (0..15)

        .align  16
.L_vec16:
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmovupd 64(%rsi),    %ymm6
        vmovupd 96(%rsi),    %ymm7
        vmulpd  (%rdx),      %ymm4, %ymm4
        vmulpd  32(%rdx),    %ymm5, %ymm5
        vmulpd  64(%rdx),    %ymm6, %ymm6
        vmulpd  96(%rdx),    %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jne     .L_vec16

        .align  16
.L_remainder:
        cmpq    $4, %rcx
        jb      .L_tail1
.L_tail4:
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L_tail4

        .align  16
.L_tail1:
        testq   %rcx, %rcx
        jz      .L_final
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm8, %xmm8      # scalar add (keeps upper lanes of accs intact)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jmp     .L_tail1

        .align  16
.L_final:
        vaddpd  %ymm3, %ymm2, %ymm2      # tree reduction of the 4 accumulators
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0      # ymm0 = [s0 s1 s2 s3]

        vextractf128 $1, %ymm0, %xmm1    # xmm1 = [s2 s3], xmm0 = [s0 s1]
        vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [A B] with A = s0+s2, B = s1+s3
        vunpckhpd %xmm0, %xmm0, %xmm2    # xmm2 = [B B]
        vaddsd  %xmm2, %xmm0, %xmm0      # xmm0 = A + B
        vaddsd  %xmm8, %xmm0, %xmm0      # add the scalar tail contribution
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
