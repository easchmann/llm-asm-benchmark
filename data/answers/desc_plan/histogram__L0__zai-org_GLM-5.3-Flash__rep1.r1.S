# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64, GNU assembler, AT&T syntax.
#
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Implementation:
#  - Zero hist with a 256-bit AVX2 zero-store loop (4 qwords per
#    iteration) plus a scalar tail of 0..3 qwords.
#  - Counting loop is scalar: load data[i], incq hist[data[i]].
#
# Fixes vs. previous version:
#  - The tail count (nbins & 3) is now computed unconditionally before
#    any branch, so nbins < 4 no longer enters the tail loop with an
#    uninitialized r11 (this was the SIGSEGV).
#  - The tail stores an actual zero (vmovq from the zeroed xmm0)
#    instead of relying on an undefined %rax.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    mov    %rcx, %r8              # r8 = hist base pointer (kept throughout)
    mov    %rdx, %r9              # r9 = nbins (byte count = nbins*8)
    vpxor  %xmm0, %xmm0, %xmm0    # ymm0 = 256 bits of zeros

    # ---- Zeroing loop, 4 qwords (32 bytes) per iteration ----
    mov    %r9, %r10
    shr    $2, %r10               # number of full 32-byte blocks
    mov    %r9, %r11
    and    $3, %r11               # remaining qwords for the tail (always computed)
.Lzero_blocks:
    test   %r10, %r10
    je     .Lzero_tail
    vmovdqu %ymm0, (%rcx)
    add    $32, %rcx
    dec    %r10
    jne    .Lzero_blocks

    # ---- Scalar tail: 0..3 remaining qwords ----
.Lzero_tail:
    test   %r11, %r11
    je     .Lcount_init
    vmovq  %xmm0, %rax            # rax = 0 (a real zero, not the undefined one)
.Lzero_tail_loop:
    mov    %rax, (%rcx)
    add    $8, %rcx
    dec    %r11
    jne    .Lzero_tail_loop

    # ---- Counting loop: one bin increment per data element ----
.Lcount_init:
    mov    %rsi, %r9              # r9 = current data pointer
    mov    %rdi, %r11             # r11 = element counter
    test   %r11, %r11
    je     .Ldone
.Lcount:
    mov    (%r9), %rdx            # rdx = v = data[i] (guaranteed 0 <= v < nbins)
    incq   (%r8,%rdx,8)           # hist[v]++
    add    $8, %r9
    dec    %r11
    jne    .Lcount

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
