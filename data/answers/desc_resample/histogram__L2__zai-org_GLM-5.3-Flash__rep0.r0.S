# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Zeroes hist[0..nbins-1] (using AVX 32-byte stores for the bulk, scalar
# stores for the remainder), then builds the histogram with a simple
# one-pass counting loop: hist[data[i]]++.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # Save the arguments we need across the zeroing phase.
    movq    %rdx, %r8               # r8 = nbins
    movq    %rcx, %r9               # r9 = hist
    movq    %r9,  %r11              # r11 = running store pointer

    # ---- Zero the hist array -------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = 0

    movq    %r8,  %r10
    shrq    $2,   %r10              # number of full 4-qword (32-byte) blocks
    testq   %r10, %r10
    je      .Lzero_tail

.Lzero_vec:
    vmovups %ymm0, (%r11)
    addq    $32,  %r11
    decq    %r10
    jne     .Lzero_vec

.Lzero_tail:
    movq    %r8,  %r10
    andq    $3,   %r10              # remaining qwords (0..3)
    je      .Lzero_done

    xorl    %eax, %eax
.Lzero_scalar:
    movq    %rax, (%r11)
    addq    $8,   %r11
    decq    %r10
    jne     .Lzero_scalar

.Lzero_done:
    # ---- Build the histogram -------------------------------------------
    # rdi = n, rsi = data, r9 = hist
.Lcount_loop:
    testq   %rdi, %rdi
    je      .Ldone

    movq    (%rsi), %rax            # rax = data[i], guaranteed 0 <= rax < nbins
    incq    (%r9, %rax, 8)          # hist[data[i]]++
    addq    $8,   %rsi
    decq    %rdi
    jne     .Lcount_loop

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
