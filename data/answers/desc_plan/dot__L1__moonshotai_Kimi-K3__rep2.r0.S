	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   %rdi = n, %rsi = x, %rdx = y
#   returns s in %xmm0
# Uses only caller-saved registers: no pushes, no stack frame, leaf function.

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 4 partial sums, all 0.0
	xorl	%eax, %eax		# i = 0 (element index)
	movq	%rdi, %rcx
	andq	$-4, %rcx		# rcx = n4 = n rounded down to multiple of 4

	# --- main vector loop: while (i < n4) process 4 doubles ---
.Lvec_loop:
	cmpq	%rcx, %rax
	jae	.Lvec_done
	vmovupd	(%rsi,%rax,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	(%rdx,%rax,8), %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate 4 partial products
	addq	$4, %rax
	jmp	.Lvec_loop
.Lvec_done:

	# --- horizontal reduction: ymm0 (4 partials) -> xmm0 scalar ---
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high half (partials 2,3)
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = {p0+p2, p1+p3}
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = high double of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low = total so far (0.0 if n < 4)

	# --- scalar tail: while (i < n) process 1 double ---
.Ltail_loop:
	cmpq	%rdi, %rax
	jae	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm1	# xmm1 = x[i]
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1	# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0	# accumulate
	addq	$1, %rax
	jmp	.Ltail_loop
.Ldone:

	vzeroupper			# avoid AVX->SSE transition penalty for caller
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
