# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI, GNU assembler (AT&T syntax)
#
# %rdi = n
# %rsi = data
# %rdx = nbins
# %rcx = hist

	.text
	.globl histogram
	.type histogram, @function
histogram:
	# -----------------------------------------------------------
	# Phase 1: zero the histogram (nbins * 8 bytes at %rcx).
	# Use 32-byte AVX stores for the bulk, then 8-byte stores for
	# the remainder, so we never write past the end of hist.
	# -----------------------------------------------------------
	vxorps  %ymm0, %ymm0, %ymm0        # ymm0 = 0
	shlq    $3, %rdx                   # bytes = nbins * 8
	xorl    %r10d, %r10d               # r10 = bytes zeroed so far
.Lzero_loop:
	movq    %rdx, %rax
	subq    %r10, %rax                 # bytes remaining
	cmpq    $32, %rax
	jb      .Lzero_tail
	vmovdqu %ymm0, (%rcx,%r10)         # zero 32 bytes
	addq    $32, %r10
	jmp     .Lzero_loop
.Lzero_tail:
	cmpq    %r10, %rdx
	jbe     .Lzero_done
	vmovq   %xmm0, (%rcx,%r10)         # zero 8 bytes
	addq    $8, %r10
	jmp     .Lzero_tail
.Lzero_done:

	# -----------------------------------------------------------
	# Phase 2: count occurrences.
	# For each element, do hist[data[i]] += 1.
	# Scalar loop: each 64-bit data value is a byte offset that is
	# guaranteed to be in [0, nbins-1], so the scale factor 8 turns
	# it into a byte offset into hist.
	# -----------------------------------------------------------
	leaq    (%rsi,%rdi,8), %r9         # r9 = one-past-end of data
.Lbin_loop:
	movq    (%rsi), %rax               # b = data[i]
	incq    (%rcx,%rax,8)              # hist[b]++
	addq    $8, %rsi
	cmpq    %r9, %rsi
	jb      .Lbin_loop

	vzeroupper
	ret
	.size histogram, .-histogram
