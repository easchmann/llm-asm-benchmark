	.globl histogram
	.text

histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	pushq  %rbp
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	# r12 = hist base, r13 = nbins
	movq   %rcx, %r12
	movq   %rdx, %r13

	vpxor  %ymm0, %ymm0, %ymm0

	# --- Phase 1: zero hist[0 .. nbins-1] ---
	movq   %r13, %r14
	shrq   $3, %r14
	movq   %r12, %r15

.Lzero_bulk:
	testq  %r14, %r14
	jle    .Lzero_tail
	vmovdqu %ymm0, (%r15)
	vmovdqu %ymm0, 32(%r15)
	addq   $64, %r15
	decq   %r14
	jmp    .Lzero_bulk

.Lzero_tail:
	movq   %r13, %r14
	andq   $7, %r14

.Lzero_tail_loop:
	testq  %r14, %r14
	jle    .Lcount_loop
	movq   $0, (%r15)
	addq   $8, %r15
	decq   %r14
	jmp    .Lzero_tail_loop

	# --- Phase 2: for i in 0..n-1: hist[data[i]]++ ---
	movq   %rdi, %r14
	movq   %rsi, %r15

.Lcount_loop:
	testq  %r14, %r14
	jle    .Ldone
	movq   (%r15), %rax
	addq   $8, %r15
	decq   %r14
	movq   (%r12,%rax,8), %r11
	incq   %r11
	movq   %r11, (%r12,%rax,8)
	jmp    .Lcount_loop

.Ldone:
	vzeroupper
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbp
	ret
