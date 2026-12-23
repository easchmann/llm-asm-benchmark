# void histogram(long n, const long *data, long nbins, long *hist)
#
# hist[b] = number of indices i with data[i] == b,  0 <= b < nbins
#
# Calling convention (System V AMD64):   rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Implementation:
#   1) hist[0 .. nbins-1] is cleared with 256-bit vector stores (scalar tail).
#   2) data is processed at 4 elements per iteration, incrementing the
#      addressed bin with a single memory read-modify-write
#      ("incq (hist,idx,8)"); a scalar loop handles the remaining 0..3 items.
#
# Since every data value is guaranteed to lie in [0, nbins-1], no bounds
# checks are needed.  Only caller-saved registers are used, no stack frame,
# no calls.

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        movq    %rdi, %r8               # r8  = n
        movq    %rdx, %rdi              # rdi = # of bins still to clear

        # ---------- clear hist[0 .. nbins-1] ----------
        vxorps  %ymm0, %ymm0, %ymm0     # 256-bit zero
        movq    %rcx, %r10              # r10 = cursor (rcx stays = hist base)

.Lzero8:
        cmpq    $8, %rdi
        jb      .Lzero4
        vmovdqu %ymm0, (%r10)           # clear 4 longs
        vmovdqu %ymm0, 32(%r10)         # clear 4 more longs
        addq    $64, %r10
        subq    $8, %rdi
        jmp     .Lzero8

.Lzero4:
        cmpq    $4, %rdi
        jb      .Lzero1
        vmovdqu %ymm0, (%r10)
        addq    $32, %r10
        subq    $4, %rdi

.Lzero1:
        testq   %rdi, %rdi
        jz      .Lzero_done
        movq    $0, (%r10)
        addq    $8, %r10
        decq    %rdi
        jnz     .Lzero1

.Lzero_done:
        # ---------- count occurrences ----------
        shlq    $3, %r8                 # r8 = 8*n = bytes left in data

.Lloop4:
        cmpq    $32, %r8
        jb      .Lloop1
        # load 4 bins indices ...
        movq    (%rsi), %rax
        movq    8(%rsi), %r10
        movq    16(%rsi), %r11
        movq    24(%rsi), %rdi
        # ... and increment the corresponding bins
        incq    (%rcx,%rax,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        incq    (%rcx,%rdi,8)
        addq    $32, %rsi
        subq    $32, %r8
        jmp     .Lloop4

.Lloop1:
        testq   %r8, %r8
        jz      .Ldone
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        subq    $8, %r8
        jnz     .Lloop1

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
