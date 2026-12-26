#
# void histogram(long n, const long *data, long nbins, long *hist);
#
# System V AMD64 ABI:
#      rdi = n      (>= 1)
#      rsi = data   (n elements, each in [0, nbins-1])
#      rdx = nbins  (>= 1)
#      rcx = hist   (nbins elements, output only, disjoint from data)
#
# Strategy:
#   * Clear all of "hist".
#   * Count.  `hist[x] += 1` is inherently serial for a single bin, so when
#     nbins is small (the partials are then cheap) the input is split over
#     four independent partial histograms kept on the stack: element i is
#     counted into partial[i mod 4].  Successive updates of one bin therefore
#     map to four different memory locations and the carried dependency is
#     broken.  At the end the four partials are added into hist.
#   * When nbins is too large for that (or n is small) a single histogram is
#     updated with an unrolled loop, which keeps several independent updates
#     in flight.
#

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                  # r15 = n
        movq    %rsi, %r14                  # r14 = data
        movq    %rdx, %r13                  # r13 = nbins
        movq    %rcx, %r12                  # r12 = hist

        # multi partial copy path only if the scratch is small and n is big
        cmpq    $1024, %r13
        ja      .Lsingle
        cmpq    $32, %r15
        jb      .Lsingle

# ------------------------------------------------------------------
# four partial histograms on the stack
# ------------------------------------------------------------------
        movq    %r13, %rax
        shlq    $5, %rax                    # size = 4 copies * nbins * 8
        subq    %rax, %rsp

        movq    %rsp, %r8                   # partial 0
        movq    %r13, %rcx
        shlq    $3, %rcx                    # stride = nbins * 8
        leaq    (%r8,%rcx), %r9             # partial 1
        leaq    (%r8,%rcx,2), %r10          # partial 2
        leaq    (%r8,%rcx,3), %r11          # partial 3

        # clear the whole scratch block (4 * nbins quadwords)
        movq    %r8, %rdi
        leaq    (,%r13,4), %rdx             # quadword count
        movq    %rdx, %rax
        shrq    $2, %rdx                    # 32 byte blocks
        vpxor   %ymm0, %ymm0, %ymm0
        testq   %rdx, %rdx
        jz      .Lmz_tail
        .p2align 4
.Lmz_loop:
        vmovdqu %ymm0,   (%rdi)
        vmovdqu %ymm0, 32(%rdi)
        vmovdqu %ymm0, 64(%rdi)
        vmovdqu %ymm0, 96(%rdi)
        addq    $128, %rdi
        decq    %rdx
        jnz     .Lmz_loop
.Lmz_tail:
        andq    $3, %rax
        jz      .Lmz_done
.Lmz_tail_loop:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lmz_tail_loop
.Lmz_done:

        movq    %r14, %rsi                  # data pointer
        movq    %r15, %rdi                  # remaining elements
        cmpq    $8, %rdi
        jb      .Lm_tail

        .p2align 4
.Lm_loop:
        movq     0(%rsi), %rax
        movq     8(%rsi), %rbx
        movq    16(%rsi), %rcx
        movq    24(%rsi), %rdx
        addq    $1, (%r8,  %rax, 8)         # element 4g+0 -> partial 0
        addq    $1, (%r9,  %rbx, 8)         # element 4g+1 -> partial 1
        addq    $1, (%r10, %rcx, 8)         # element 4g+2 -> partial 2
        addq    $1, (%r11, %rdx, 8)         # element 4g+3 -> partial 3
        movq    32(%rsi), %rax
        movq    40(%rsi), %rbx
        movq    48(%rsi), %rcx
        movq    56(%rsi), %rdx
        addq    $1, (%r8,  %rax, 8)
        addq    $1, (%r9,  %rbx, 8)
        addq    $1, (%r10, %rcx, 8)
        addq    $1, (%r11, %rdx, 8)
        addq    $64, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lm_loop

.Lm_tail:
        testq   %rdi, %rdi
        jz      .Lm_merge
.Lm_tail_loop:
        movq    (%rsi), %rax
        addq    $1, (%r8, %rax, 8)          # tail may use partial 0 only
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lm_tail_loop

# merge: hist[j] = p0[j] + p1[j] + p2[j] + p3[j]
.Lm_merge:
        movq    %r12, %rdi
        movq    %r13, %rcx
        shrq    $2, %rcx                    # 4 quadwords per step
        jz      .Lm_merge_tail
        .p2align 4
.Lm_merge_loop:
        vmovdqu (%r8),      %ymm0
        vmovdqu (%r9),      %ymm1
        vmovdqu (%r10),     %ymm2
        vmovdqu (%r11),     %ymm3
        vpaddq  %ymm1, %ymm0, %ymm0
        vpaddq  %ymm3, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdi)
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lm_merge_loop
.Lm_merge_tail:
        movq    %r13, %rcx
        andq    $3, %rcx
        jz      .Lmulti_done
.Lm_merge_tail_loop:
        movq    (%r8),  %rax
        addq    (%r9),  %rax
        addq    (%r10), %rax
        addq    (%r11), %rax
        movq    %rax, (%rdi)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lm_merge_tail_loop
.Lmulti_done:
        movq    %r13, %rax
        shlq    $5, %rax
        addq    %rax, %rsp
        jmp     .Lepilogue

# ------------------------------------------------------------------
# one histogram, no scratch
# ------------------------------------------------------------------
.Lsingle:
        movq    %r12, %rdi                  # clear hist
        movq    %r13, %rdx
        movq    %rdx, %rax
        shrq    $2, %rdx                    # 32 byte blocks
        vpxor   %ymm0, %ymm0, %ymm0
        testq   %rdx, %rdx
        jz      .Lsz_tail
        .p2align 4
.Lsz_loop:
        vmovdqu %ymm0,   (%rdi)
        vmovdqu %ymm0, 32(%rdi)
        vmovdqu %ymm0, 64(%rdi)
        vmovdqu %ymm0, 96(%rdi)
        addq    $128, %rdi
        decq    %rdx
        jnz     .Lsz_loop
.Lsz_tail:
        andq    $3, %rax
        jz      .Lsz_done
.Lsz_tail_loop:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lsz_tail_loop
.Lsz_done:

        movq    %r14, %rsi                  # data pointer
        movq    %r15, %rdi                  # remaining elements
        cmpq    $8, %rdi
        jb      .Ls_tail

        .p2align 4
.Ls_loop:
        movq     0(%rsi), %rax
        movq     8(%rsi), %rbx
        movq    16(%rsi), %rcx
        movq    24(%rsi), %rdx
        movq    32(%rsi), %r8
        movq    40(%rsi), %r9
        movq    48(%rsi), %r10
        movq    56(%rsi), %r11
        addq    $1, (%r12, %rax,  8)
        addq    $1, (%r12, %rbx,  8)
        addq    $1, (%r12, %rcx,  8)
        addq    $1, (%r12, %rdx,  8)
        addq    $1, (%r12, %r8,   8)
        addq    $1, (%r12, %r9,   8)
        addq    $1, (%r12, %r10,  8)
        addq    $1, (%r12, %r11,  8)
        addq    $64, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Ls_loop

.Ls_tail:
        testq   %rdi, %rdi
        jz      .Lepilogue
.Ls_tail_loop:
        movq    (%rsi), %rax
        addq    $1, (%r12, %rax, 8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Ls_tail_loop

.Lepilogue:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
