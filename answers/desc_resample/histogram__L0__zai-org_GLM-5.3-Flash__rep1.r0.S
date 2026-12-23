    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 args:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Algorithm:
#   1) Zero hist[0..nbins-1]: 4-wide AVX stores for the bulk (without
#      overshooting the buffer), scalar stores for the remainder.
#   2) Histogram pass: scalar gather-and-increment loop (scatter stores
#      cannot be vectorized safely here).
#
# Registers used:
#   rsi = data cursor, rdi = remaining elements
#   rcx = hist cursor during zeroing
#   rax = scratch / data value
#   r8  = remaining bins (zero) / loop counter
#   r10 = number of 4-bin chunks
#   ymm0 = zero
histogram:
    # ---- Phase 1: zero hist[0..nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0        # ymm0 = 0

    movq    %rdx, %r10                 # r10 = nbins
    shrq    $2, %r10                   # r10 = number of 4-long chunks
    testq   %r10, %r10
    jz      .Lzero_tail

.Lzero_vec:
    vmovdqu %ymm0, (%rcx)              # zero 4 longs
    addq    $32, %rcx
    decq    %r10
    jnz     .Lzero_vec

.Lzero_tail:
    movq    %rdx, %r8                  # r8 = nbins
    andq    $3, %r8                    # remainder (0..3) longs
    testq   %r8, %r8
    jz      .Lzero_done

.Lzero_scalar:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %r8
    jnz     .Lzero_scalar

.Lzero_done:
    vzeroupper                          # clear upper halves of ymm regs

    # ---- Phase 2: count occurrences ----
    # rdi = n, rsi = data, rcx = hist (rcx no longer needed ascursor;
    # keep it as the hist base for indexed addressing)
    testq   %rdi, %rdi
    jz      .Ldone

    subq    $8, %rsi                   # pre-decrement so ptr bump is simple

.Lcount_loop:
    addq    $8, %rsi
    movq    (%rsi), %rax               # rax = data[i]
    incq    (%rcx,%rax,8)              # hist[data[i]]++
    decq    %rdi
    jnz     .Lcount_loop

.Ldone:
    ret
.Lfunc_end:
    .size histogram, .Lfunc_end - histogram
