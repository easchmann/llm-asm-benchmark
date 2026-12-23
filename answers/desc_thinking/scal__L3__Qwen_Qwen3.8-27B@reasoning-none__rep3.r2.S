	.text
	.globl scal
	.type scal, @function

scal:
	# System V: rdi=n, xmm0=a, rdx=x
	movapd xmm1, xmm0
	movq   rax, rdi
	movq   rcx, rdx

	# If n is odd, handle one element first
	testq  rax, $1
	jne    .do_odd

	# n is even, go directly to pair loop
	jmp    .pair_loop

.do_odd:
	movsd  xmm2, (rcx)
	mulsd  xmm2, xmm1
	movsd  (rcx), xmm2
	addq   rcx, $8
	subq   rax, $1

.pair_loop:
	testq  rax, $1
	je     .finish

	# Process 2 doubles
	movapd xmm2, (rcx)
	mulpd  xmm2, xmm1
	movapd (rcx), xmm2
	addq   rcx, $16
	subq   rax, $2
	jmp    .pair_loop

.finish:
	ret

	.size scal, .-scal
