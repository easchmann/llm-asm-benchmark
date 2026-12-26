	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n (>= 1), rsi = x, rdx = y;  result returned in xmm0
#   rax = byte offset, rcx = limit of 16-wide loop,
#   r8 = limit of 4-wide loop, r9 = total byte size,
#   ymm0..ymm3 = accumulators, ymm4..ymm7 = x loads (y is a memory src operand)
dot:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	leaq	(,%rdi,8), %r9		# r9  = 8*n              (total bytes)
	movq	%r9, %r8
	andq	$-32, %r8		# r8  = (8*n) & -32      (n & -4  elements)
	movq	%r9, %rcx
	andq	$-128, %rcx		# rcx = (8*n) & -128     (n & -16 elements)
	xorl	%eax, %eax		# rax = byte offset 0

	# main loop: 16 doubles (128 bytes) per iteration
.Lloop16:
	cmpq	%rcx, %rax
	jae	.Lend16
	vmovupd	(%rsi,%rax), %ymm4
	vmovupd	32(%rsi,%rax), %ymm5
	vmulpd	(%rdx,%rax), %ymm4, %ymm4
	vmovupd	64(%rsi,%rax), %ymm6
	vmulpd	32(%rdx,%rax), %ymm5, %ymm5
	vmovupd	96(%rsi,%rax), %ymm7
	vmulpd	64(%rdx,%rax), %ymm6, %ymm6
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	96(%rdx,%rax), %ymm7, %ymm7
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rax
	jmp	.Lloop16
.Lend16:

	# secondary loop: 4 doubles (32 bytes) per iteration
.Lloop4:
	cmpq	%r8, %rax
	jae	.Lend4
	vmovupd	(%rsi,%rax), %ymm4
	vmulpd	(%rdx,%rax), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Lloop4
.Lend4:

	# horizontal reduction of ymm0..ymm3 -> xmm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# 4 partial sums in ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 partial sums in xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# total in xmm0[63:0]

	# scalar tail: 0..3 remaining doubles
.Ltail:
	cmpq	%r9, %rax
	jae	.Ldone
	vmovsd	(%rsi,%rax), %xmm1
	vmulsd	(%rdx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ltail
.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
