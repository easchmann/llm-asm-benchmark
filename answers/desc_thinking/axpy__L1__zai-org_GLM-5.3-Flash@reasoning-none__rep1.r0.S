# =============================================================================
# axpy.S
#
#   void axpy(long n, double a, const double *x, double *y)
#
#   for i = 0 .. n-1:   y[i] = a * x[i] + y[i]
#
# System V AMD64 (Linux) argument passing:
#   rdi  : n      (64-bit count, n >= 1)
#   xmm0 : a      (double; only the low 64 bits are significant)
#   rsi  : x      (const double *, read-only)
#   rdx  : y      (double *, read + write; does not overlap x)
#
# Strategy:
#   * broadcast the scalar multiplier once into ymm0;
#   * unaligned 256-bit loads/stores, so no alignment is assumed for x or y;
#   * main loop: 16 doubles (4 x YMM) per iteration,
#     middle loop: 4 doubles (1 x YMM) per iteration,
#     scalar tail: remaining 0..3 doubles;
#   * no accesses past the end of either array;
#   * instruction set: SSE2/VEX (AVX) only - no FMA, no AVX-512;
#   * leaf function: no stack frame; all clobbered registers
#     (rax, rsi, rdx, xmm/ymm0..ymm4) are caller-saved;
#   * vzeroupper before ret avoids AVX <=> legacy-SSE transition
#     penalties in code executed by the caller afterwards.
# =============================================================================

        .text
        .p2align        4
        .globl          axpy
        .type           axpy, @function

axpy:
        # -------- broadcast the scalar a into every lane of ymm0 ----------
        vunpcklpd       %xmm0, %xmm0, %xmm0         # xmm0 = [ a | a ]
        vinsertf128     $1, %xmm0, %ymm0, %ymm0     # ymm0 = [ a | a | a | a ]

        movq            %rdi, %rax                  # rax = elements remaining

        # -------- main loop: 16 doubles per iteration ---------------------
.Lmain16:
        cmpq            $16, %rax
        jb              .Lvec4                      # fewer than 16 left?
        vmovupd         0(%rsi), %ymm1              # x[i+0  .. i+3 ]
        vmovupd        32(%rsi), %ymm2              # x[i+4  .. i+7 ]
        vmovupd        64(%rsi), %ymm3              # x[i+8  .. i+11]
        vmovupd        96(%rsi), %ymm4              # x[i+12 .. i+15]
        vmulpd          %ymm0, %ymm1, %ymm1         # a * x
        vmulpd          %ymm0, %ymm2, %ymm2
        vmulpd          %ymm0, %ymm3, %ymm3
        vmulpd          %ymm0, %ymm4, %ymm4
        vaddpd          0(%rdx), %ymm1, %ymm1       #  + y
        vaddpd         32(%rdx), %ymm2, %ymm2
        vaddpd         64(%rdx), %ymm3, %ymm3
        vaddpd         96(%rdx), %ymm4, %ymm4
        vmovupd         %ymm1, 0(%rdx)              # -> y
        vmovupd         %ymm2, 32(%rdx)
        vmovupd         %ymm3, 64(%rdx)
        vmovupd         %ymm4, 96(%rdx)
        addq            $128, %rsi                  # advance x by 16 doubles
        addq            $128, %rdx                  # advance y by 16 doubles
        subq            $16,  %rax
        jne             .Lmain16

        # -------- middle loop: 4 doubles per iteration --------------------
.Lvec4:
        cmpq            $4, %rax
        jb              .Lscalar                    # fewer than 4 left?
        vmovupd         0(%rsi), %ymm1              # x[i .. i+3]
        vmulpd          %ymm0, %ymm1, %ymm1         # a * x
        vaddpd          0(%rdx), %ymm1, %ymm1       #  + y
        vmovupd         %ymm1, 0(%rdx)              # -> y
        addq            $32, %rsi                   # advance x by 4 doubles
        addq            $32, %rdx                   # advance y by 4 doubles
        subq            $4,  %rax
        jne             .Lvec4

        # -------- scalar tail: 0..3 remaining doubles ---------------------
.Lscalar:
        testq           %rax, %rax
        je              .Ldone
.Lscalar_loop:
        vmovsd          0(%rsi), %xmm1              # x[i]
        vmulsd          %xmm0, %xmm1, %xmm1         # a * x[i]
        vaddsd          0(%rdx), %xmm1, %xmm1      #  + y[i]
        vmovsd          %xmm1, 0(%rdx)              # -> y[i]
        addq            $8, %rsi                    # advance by 1 double
        addq            $8, %rdx
        subq            $1, %rax
        jne             .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size           axpy, .-axpy
        .section        .note.GNU-stack,"",@progbits
