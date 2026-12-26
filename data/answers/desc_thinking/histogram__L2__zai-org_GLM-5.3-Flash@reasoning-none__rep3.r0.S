# ---------------------------------------------------------------------------
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64, GNU assembler, AT&T syntax:
#   1st arg n     -> %rdi
#   2nd arg data  -> %rsi
#   3rd arg nbins -> %rdx
#   4th arg hist  -> %rcx
#
# Computes: for 0 <= b < nbins,  hist[b] = #{ i in [0,n) : data[i] == b }.
# hist is output-only (initial contents undefined), so it is zeroed first.
# All values in data lie in [0, nbins-1] and the arrays do not overlap,
# so no bounds checks or aliasing handling are needed.
# ---------------------------------------------------------------------------

        .text
        .align  16
        .globl  histogram
        .type   histogram, @function
histogram:
.cfi_startproc
        # ---- stash the arguments we still need after the zeroing pass ----
        movq    %rdi, %r8               # r8  = n
        movq    %rsi, %r9               # r9  = data
        movq    %rcx, %r10              # r10 = hist (base pointer)

        # =================== Pass 1: zero hist[0..nbins-1] ================
        vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 0 (four longs of zeros)

.Lzero_vec:                             # main chunks: 4 longs (32 bytes)
        cmpq    $4, %rdx
        jb      .Lzero_tail
        vmovdqu %ymm0, (%rcx)
        addq    $32, %rcx
        subq    $4, %rdx
        jmp     .Lzero_vec

.Lzero_tail:                            # 2 remaining longs?
        cmpq    $2, %rdx
        jb      .Lzero_last
        vmovdqu %xmm0, (%rcx)           # unaligned 16-byte store is legal
        addq    $16, %rcx
        subq    $2, %rdx

.Lzero_last:                            # 1 remaining long?
        testq   %rdx, %rdx
        jz      .Lzero_done
        movq    $0, (%rcx)

.Lzero_done:
        movq    %r10, %rcx              # restore hist base pointer
        movq    %r8,  %rdx              # rdx = n
        movq    %r9,  %rsi              # rsi = data

        # ================= Pass 2: histogram accumulation =================
        # hist[data[i]]++ , unrolled 4 elements per iteration.
.Lcount_vec:
        cmpq    $4, %rdx
        jb      .Lcount_1
        movq    0(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    8(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    16(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    24(%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $32, %rsi
        subq    $4, %rdx
        jmp     .Lcount_vec

.Lcount_1:                              # leftover elements, one at a time
        testq   %rdx, %rdx
        jz      .Ldone
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %rdx
        jmp     .Lcount_1

.Ldone:
        xorl    %eax, %eax
        ret
.cfi_endproc
        .size   histogram, .-histogram
