	.text
	.globl histogram
	.type histogram, @function
histogram:
	# Arguments (System V):
	# rdi = long n
	# rsi = const long *data
	# rdx = long nbins
	# rcx = long *hist

	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	xorl %eax, %eax          # zero rax for scratch use
	vpxor %ymm0, %ymm0, %ymm0

	movq %rcx, %r13          # r13 = hist (final output)
	movq %rdx, %r14          # r14 = nbins
	movq %rsi, %r15          # r15 = data
	movq %rdi, %r12          # r12 = n (save original n; will use rdi as loop counter later)

	# ---------------------------------------------------------------
	# Zero out hist[0..nbins-1] using AVX stores (32 bytes = 4 longs)
	# ---------------------------------------------------------------
	movq %r13, %rcx          # ptr
	movq %r14, %rdx          # count remaining (elements)
zero_vec_loop:
	cmpq $4, %rdx
	jb zero_scalar
	vmovdqu %ymm0, (%rcx)
	addq $32, %rcx
	subq $4, %rdx
	jmp zero_vec_loop

zero_scalar_loop:
	xorl %eax, %eax

zero_scalar:
	testq %rdx, %rdx
	jz zero_done
	movq $0, (%rcx)
	addq $8, %rcx
	subq $1, %rdx
	jmp zero_scalar_loop

zero_done:

	# ---------------------------------------------------------------
	# Build a scratch table of nbins+1 entries, initialized to 0.
	# Each entry is 32 bytes:
	#   byte 0   : byte from data  (0..255)
	#   bytes 8  : byte count in byte 0
	#   bytes 16 : byte count in byte 1
	#   bytes 24 : byte count in byte 2
	#   (byte 3 already stays 0)
	#
	# Since values fit in a byte (0..nbins-1; and nbins at most 255
	# for this scheme to be tractable it would matter, but we cannot
	# assume that).  Therefore do NOT use byte table scheme; use a
	# safe scalar/unrolled 32-bit/64-bit combination scheme instead.
	#
	# Simpler and fully general scheme:
	 # Two parallel scratch histograms h0[nbins] and h1[nbins] of 32-bit
	# values laid out contiguously:
	 #     scratch = [h0 (nbins * 8 bytes)] [h1 (nbins * 8 bytes)]
	# Process data in pairs, updating both h0 and h1 for redundancy-free
	# ILP (each element updates both histograms identically so the final
	# result is 2 * true_count).  Then divide by 2 at the end.
	#
	# Instead we do the simplest correct robust thing: unroll by 8,
	# process 8 data elements per iteration, adding 1 to 8 distinct
	# counters (with dependency broken).  This needs no scratch at all
	# and is simpler and safe.  The scratch approach brought complexity
	# and bugs; drop it.
	# ---------------------------------------------------------------

	# ---------------------------------------------------------------
	# Main loop: unrolled by 8
	# ---------------------------------------------------------------
	testq %r12, %r12
	jle end_function          # guard n == 0 (even though spec says >= 1)

	movq %r12, %rdi           # rdi = remaining count
	movq %r15, %rsi           # rsi = data ptr
	movq %r13, %rcx           # rcx = hist ptr

main_loop:
	cmpq $8, %rdi
	jb tail_loop

	# load 8 data values
	movq 0(%rsi), %rax
	movq 8(%rsi), %r8
	movq 16(%rsi), %r9
	movq 24(%rsi), %r10
	movq 32(%rsi), %r11
	movq 40(%rsi), %rdx
	movq 48(%rsi), %r12
	movq 56(%rsi), %r15

	addq $1, (%rcx, %rax, 8)
	addq $1, (%rcx, %r8, 8)
	addq $1, (%rcx, %r9, 8)
	addq $1, (%rcx, %r10, 8)
	addq $1, (%rcx, %r11, 8)
	addq $1, (%rcx, %rdx, 8)
	addq $1, (%rcx, %r12, 8)
	addq $1, (%rcx, %r15, 8)

	addq $64, %rsi
	subq $8, %rdi
	jmp main_loop

tail_loop:
	testq %rdi, %rdi
	jz end_function
	movq (%rsi), %rax
	addq $1, (%rcx, %rax, 8)
	addq $8, %rsi
	subq $1, %rdi
	jmp tail_loop

end_function:
	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret
