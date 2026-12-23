# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64, GNU assembler, AT&T syntax.
#
# Implementation notes (correcting/simplifying the plan):
#  - Zeroing hist does not need gathers at all: the output values are
#    known to be zero, so a plain 256-bit zero store loop (AVX2,
#    vmovdqu, no alignment requirement) plus a short scalar tail is
#    both correct and fast. The plan's block/gather-compensation
#    machinery for zeroing was unnecessary; it is dropped here.
#  - The counting loop is scalar: mov data[i]; incq hist[v]. No
#    gather is used because qword gathers (vpgatherqq) on AVX2 pay a
#    heavy port-5 aggregate penalty per lane and random histograms do
#    not benefit from speculative gathers. Per-qword handling avoids
#    all cache-block boundary issues discussed in the plan.
#  - Data values are guaranteed in [0, nbins-1], so no bounds
#    clamping is required. All index arithmetic (v*8 <= 8*(nbins-1))
#    fits comfortably in a signed 64-bit qword.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    mov    %rcx, %r8              # r8 = hist base pointer (kept throughout)
    mov    %rdx, %r9              # r9 = nbins
    vpxor  %xmm0, %xmm0, %xmm0    # ymm0 = 256 bits of zeros

    # ---- Zeroing loop, 4 qwords (32 bytes) per iteration ----
    mov    %r9, %r10
    shr    $2, %r10               # number of full 32-byte blocks
.Lzero_blocks:
    test   %r10, %r10
    je     .Lzero_tail
    vmovdqu %ymm0, (%rcx)
    add    $32, %rcx
    dec    %r10
    jne    .Lzero_blocks

    # ---- Scalar tail: 0..3 remaining qwords ----
    mov    %r9, %r11
    and    $3, %r11
.Lzero_tail:
    test   %r11, %r11
    je     .Lcount_init
    mov    %rax, (%rcx)           # rax is already zero
    add    $8, %rcx
    dec    %r11
    jne    .Lzero_tail

    # ---- Counting loop: one bin increment per data element ----
.Lcount_init:
    mov    %rsi, %r9              # r9 = current data pointer
    mov    %rdi, %r11             # r11 = element counter
    test   %r11, %r11
    je     .Ldone
.Lcount:
    mov    (%r9), %rdx            # rdx = v = data[i] (guaranteed < nbins)
    incq   (%r8,%rdx,8)           # hist[v]++
    add    $8, %r9
    dec    %r11
    jne    .Lcount

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
