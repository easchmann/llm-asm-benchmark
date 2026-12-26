/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI: rdi = n, rsi = data, rdx = nbins, rcx = hist
 * data: n longs, each in [0, nbins-1];  hist: nbins longs (output).
 * No calls, no callee-saved registers used -> leaf function.
 *
 * Paths:
 *   - nbins == 1           -> hist[0] = n
 *   - nbins <= 8, n >= 64  -> 4-way "lane" path (counters spread over 4
 *                             independent memory lanes so that repeated
 *                             bin indices do not build long dependency
 *                             chains), then merge the lanes.
 *   - otherwise            -> AVX2 zeroing + 4-way unrolled counting loop.
 *
 * Everything is written with unaligned stores (vmovdqu), so no alignment
 * assumptions are made about the caller's buffers.
 */

        .text
        .p2align 4

        .globl  histogram
        .type   histogram, @function

histogram:
        # ---- trivial case: only one bin ----
        cmpq    $1, %rdx
        jne     .Ldispatch
        movq    %rdi, (%rcx)
        ret

.Ldispatch:
        # pick a path
        cmpq    $8, %rdx                # many bins -> plain path
        ja      .Lplain
        cmpq    $64, %rdi               # few bins, plenty of data -> lane path
        jae     .Llane
        # small n: plain path

        .p2align 4
.Lplain:
        # rdi = n, rsi = data, rdx = nbins, rcx = hist

        # ---------- 1) zero hist ----------
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %r8               # write pointer
        movq    %rdx, %r9               # nbins (copy)
        shrq    $2, %rdx                # number of full 32-byte blocks
        jz      .Lz_rem

        .p2align 4
.Lz_loop:
        vmovdqu %ymm0, (%r8)
        addq    $32, %r8
        decq    %rdx
        jnz     .Lz_loop

.Lz_rem:
        andq    $3, %r9                 # 0..3 qwords left
        jz      .Lz_done
        cmpq    $2, %r9
        jb      .Lz_one                 # exactly one qword
        vmovdqu %xmm0, (%r8)            # two qwords
        addq    $16, %r8
        subq    $2, %r9
        jz      .Lz_done
.Lz_one:
        movq    $0, (%r8)               # one qword
.Lz_done:

        # ---------- 2) counting ----------
        movq    %rdi, %r11
        andq    $3, %rdi                # tail length (0..3)
        subq    %rdi, %r11
        shrq    $2, %r11                # number of 4-element chunks
        testq   %r11, %r11
        jz      .Lp_tail

        .p2align 4
.Lp_loop:
        movq    (%rsi), %rax
        movq    8(%rsi), %r8
        movq    16(%rsi), %r9
        movq    24(%rsi), %r10
        addq    $32, %rsi

        addq    $1, (%rcx, %rax, 8)
        addq    $1, (%rcx, %r8, 8)
        addq    $1, (%rcx, %r9, 8)
        addq    $1, (%rcx, %r10, 8)

        decq    %r11
        jnz     .Lp_loop

.Lp_tail:
        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lp_tail_loop:
        movq    (%rsi), %rax
        addq    $1, (%rcx, %rax, 8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lp_tail_loop

.Ldone:
        ret

        #################################################################
        #  Lane path: 4 lanes of 8 bins each live at
        #  rsp+0, rsp+64, rsp+128, rsp+192  (each lane holds 8 qwords).
        #  Consecutive data elements go to different lanes, so the
        #  increment chains (which cost ~5 cycles for the same address)
        #  are spread over 4 elements and no longer throttle the loop.
        #  Lanes are merged afterwards onto hist.
        #################################################################
        .p2align 4
.Llane:
        # rdi = n, rsi = data, rdx = nbins (<= 8), rcx = hist
        movq    %rcx, %r11              # r11 = hist (temp)
        movq    %rdx, %rcx              # rcx = nbins
        movq    %r11, %rdx              # rdx = hist

        # scratch: 4 lanes * 8 bins * 8 bytes = 256 bytes
        subq    $256, %rsp
        vpxor   %ymm0, %ymm0, %ymm0
        vmovdqu %ymm0,   0(%rsp)
        vmovdqu %ymm0,  32(%rsp)
        vmovdqu %ymm0,  64(%rsp)
        vmovdqu %ymm0,  96(%rsp)
        vmovdqu %ymm0, 128(%rsp)
        vmovdqu %ymm0, 160(%rsp)
        vmovdqu %ymm0, 192(%rsp)
        vmovdqu %ymm0, 224(%rsp)

        .p2align 4
.Ll_loop:
        cmpq    $4, %rdi
        jb      .Ll_tail

        movq    (%rsi), %rax            # value for lane 0
        movq    8(%rsi), %r8            # value for lane 1
        movq    16(%rsi), %r9           # value for lane 2
        movq    24(%rsi), %r10          # value for lane 3
        addq    $32, %rsi

        addq    $1,   0(%rsp, %rax, 8)  # lane 0
        addq    $1,  64(%rsp, %r8, 8)   # lane 1
        addq    $1, 128(%rsp, %r9, 8)   # lane 2
        addq    $1, 192(%rsp, %r10, 8)  # lane 3

        subq    $4, %rdi
        jmp     .Ll_loop

.Ll_tail:                               # 0..3 remaining elements
        testq   %rdi, %rdi
        jz      .Ll_combine

        .p2align 4
.Ll_tail_loop:
        movq    (%rsi), %rax
        addq    $1, 0(%rsp, %rax, 8)    # any lane is fine for the tail
        addq    $8, %rsi
        decq    %rdi
        jnz     .Ll_tail_loop

.Ll_combine:
        xorq    %rax, %rax              # b = 0

        .p2align 4
.Ll_cloop:
        movq      0(%rsp, %rax, 8), %r8         # lane 0
        addq     64(%rsp, %rax, 8), %r8         # + lane 1
        addq    128(%rsp, %rax, 8), %r8         # + lane 2
        addq    192(%rsp, %rax, 8), %r8         # + lane 3
        movq    %r8, (%rdx, %rax, 8)            # hist[b] = sum
        incq    %rax
        cmpq    %rcx, %rax
        jne     .Ll_cloop

        addq    $256, %rsp
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack, "", @progbits
