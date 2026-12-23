# void histogram(long n, const long *data, long nbins, long *hist);
#
# x86-64 / System V:   rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
#
# Register usage (only caller-saved registers, no stack traffic):
#   r8  = n  (in the end: number of elements still to process)
#   rsi = data cursor
#   rcx = hist base
#   rax, rdx, r9, r10, r11 = scratch
#
# Idea: zero the output array, then stream over data and do an increment per
# element.  Two update loops are provided:
#   * plain loop  : 4-way unrolled, used when the histogram is small enough
#                   (<= 64 KiB) that all the update traffic lives in L1/L2,
#                   where the hardware cache prefetcher already streams data.
#   * prefetch loop: additionally reads the data words 128 elements ahead and
#                   issues PREFETCHT0 for the corresponding histogram lines.
#                   This hides the long dependency chains (load/add/store) that
#                   arise when hist does not fit in the caches.

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        movq    %rdi, %r8                       # r8 = n

        # ------------------------ zero the histogram ------------------------
        leaq    (%rcx,%rdx,8), %r11             # r11 = hist + nbins (one past end)
        movq    %rcx, %rdi                      # destination cursor
        movq    %rdx, %rax
        andq    $-4, %rax                       # molt 4 (qwords)
        leaq    (%rcx,%rax,8), %r9              # end of the 32-byte region
        vpxor   %ymm0, %ymm0, %ymm0
        cmpq    %rdi, %r9
        jbe     .Lzero_tail
.Lzero_avx:
        vmovdqu %ymm0, (%rdi)
        addq    $32, %rdi
        cmpq    %rdi, %r9
        ja      .Lzero_avx
.Lzero_tail:
        cmpq    %rdi, %r11
        jbe     .Lzero_done
        xorl    %eax, %eax
.Lzero_q:
        movq    %rax, (%rdi)
        addq    $8, %rdi
        cmpq    %rdi, %r11
        ja      .Lzero_q
.Lzero_done:

        # ------------------------ choose a loop -----------------------------
        cmpq    $8192, %rdx                     # hist <= 64 KiB: plain loop
        jbe     .Lplain_full
        cmpq    $256, %r8                       # too short for prefetching
        jb      .Lplain_full
        movq    %r8, %rax
        subq    $132, %rax                      # n - (DIST + 4), DIST = 128
        jb      .Lplain_full
        shrq    $2, %rax                        # 4-wide blocks in the prefetch loop
        testq   %rax, %rax
        jz      .Lplain_full

        movq    %rax, %rdx
        shlq    $2, %rdx
        subq    %rdx, %r8                       # r8 = elements left after the loop

        .p2align 4
.Lpf_loop:
        movq    (%rsi), %r9
        movq    8(%rsi), %r10
        movq    16(%rsi), %r11
        movq    24(%rsi), %rdx
        addq    $1, (%rcx,%r9,8)
        addq    $1, (%rcx,%r10,8)
        addq    $1, (%rcx,%r11,8)
        addq    $1, (%rcx,%rdx,8)

        # warm the histogram lines of the block 128 elements further on
        movq    1024(%rsi), %r9
        movq    1032(%rsi), %r10
        movq    1040(%rsi), %r11
        movq    1048(%rsi), %rdx
        prefetcht0 (%rcx,%r9,8)
        prefetcht0 (%rcx,%r10,8)
        prefetcht0 (%rcx,%r11,8)
        prefetcht0 (%rcx,%rdx,8)

        addq    $32, %rsi
        decq    %rax
        jnz     .Lpf_loop

        movq    %r8, %rdi
        jmp     .Lplain_run

.Lplain_full:
        movq    %r8, %rdi                       # rdi = elements left
.Lplain_run:
        testq   %rdi, %rdi
        jz      .Ldone
        movq    %rdi, %rax
        andl    $3, %eax                        # remaining tail elements
        shrq    $2, %rdi                        # 4-wide blocks
        testq   %rdi, %rdi
        jz      .Lplain_tail

        .p2align 4
.Lplain_loop:
        movq    (%rsi), %r9
        movq    8(%rsi), %r10
        movq    16(%rsi), %r11
        movq    24(%rsi), %rdx
        addq    $1, (%rcx,%r9,8)
        addq    $1, (%rcx,%r10,8)
        addq    $1, (%rcx,%r11,8)
        addq    $1, (%rcx,%rdx,8)
        addq    $32, %rsi
        decq    %rdi
        jnz     .Lplain_loop

.Lplain_tail:
        testq   %rax, %rax
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rdx
        addq    $8, %rsi
        addq    $1, (%rcx,%rdx,8)
        decq    %rax
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
