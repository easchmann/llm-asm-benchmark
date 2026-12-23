	.text
	.globl scal
	.type scal, @function

scal:
	# System V: rdi=n, xmm0=a, rdx=x
	# Save a in a register we'll use throughout
	movapd xmm1, xmm0
	movq   rax, rdi
	movq   rcx, rdx

	# If n is odd, handle one element first
	testq  $1, rax
	jne    .do_odd

	# n is even, go directly to pair loop
	jmp    .pair_loop

.do_odd:
	movsd  xmm2, (rcx)
	mulsd  xmm2, xmm1
	movsd  (rcx), xmm2
	addq   $8, rcx
	subq   $1, rax

.pair_loop:
	testq  $1, rax
	je     .finish

	# Process 2 doubles
	movapd xmm2, (rcx)
	mulpd  xmm2, xmm1
	movapd (rcx), xmm2
	addq   $16, rcx
	subq   $2, rax
	jmp    .pair_loop

.finish:
	ret

	.size scal, .-scal
