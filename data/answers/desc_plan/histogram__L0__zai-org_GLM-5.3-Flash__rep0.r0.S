# histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 calling convention:
#   rdi = n           (>= 1)
#   rsi = data        (n longs)
#   rdx = nbins       (>= 1)
#   rcx = hist        (nbins longs, output only, initially undefined)
#
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;

    .text
    .globl  histogram
    .p2align 4
histogram:
    # Prologue: rbx is callee-saved and holds the hist base for the whole
    # function, since rcx has to be reused as the zeroing destination.
    push    %rbx
    mov     %rcx, %rbx              # rbx = hist

# ---------------------------------------------------------------------
# Phase 1: zero hist[0 .. nbins-1]
#   rdx = nbins (counter of longs left to zero)
#   rcx = write pointer into hist
#   rsi (data) and rdi (n) are untouched here and remain valid for phase 2.
#   Vector loop: 4 longs (32 bytes) per iteration via two SSE2 movdqu
#   stores. SSE2 is baseline on x86-64, so no CPUID detection is needed
#   (CPUID would also clobber rbx, which we must not do).
# ---------------------------------------------------------------------
    pxor    %xmm0, %xmm0            # zeroed once, outside the loop
    mov     %rdx, %rdx              # (nop: counter already in rdx)

    jmp     .Lzero_check
.Lzero_loop:
    movdqu  %xmm0, (%rcx)           # zero longs b..b+1   (16 bytes)
    movdqu  %xmm0, 16(%rcx)         # zero longs b+2..b+3 (16 bytes)
    add     $32, %rcx
    sub     $4, %rdx
.Lzero_check:
    cmp     $4, %rdx
    jae     .Lzero_loop             # while (rdx >= 4) vector store

    # Tail: 0..3 remaining longs, one qword per iteration.
    test    %rdx, %rdx
    jz      .Lcount_setup
.Lzero_tail:
    movq    $0, (%rcx)
    add     $8, %rcx
    dec     %rdx
    jnz     .Lzero_tail

# ---------------------------------------------------------------------
# Phase 2: count occurrences.
#   Scalar, because hist[data[i]]++ is an indexed read-modify-write with
#   data-dependent duplicates: a vector gather/add/store would double-
#   count equal bins within a chunk and AVX2 has no scatter instruction.
#   rsi = data pointer (survived phase 1), advancing 8 bytes per element
#   rdi = n (survived phase 1), counting down to 0
#   rbx = hist base; scale factor 8 in the addressing matches sizeof(long).
#   Bin indices are guaranteed in [0, nbins-1], so no bounds clamping.
# ---------------------------------------------------------------------
.Lcount_setup:
.Lcount_loop:
    mov     (%rsi), %rax            # rax = data[i]
    add     $8, %rsi
    incq    (%rbx,%rax,8)           # hist[data[i]]++
    dec     %rdi
    jnz     .Lcount_loop

    # Epilogue
    pop     %rbx
    ret
