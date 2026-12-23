/* trmv: y[i] = sum_{j=0..i} L[i*n+j] * x[j] */
	.text
	.globl	trmv
	.type	trmv, @function

trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	pushq	%rbx			# save callee-saved

	# r8 = i, r9 = len = i+1, r10 = j, r11 = L row pointer
	xorl	%r8d, %r8d		# i = 0

.Louter:
	cmpq	%rdi, %r8
	jge	.Ldone			# i >= n? exit

	leaq	1(%r8), %r9		# len = i+1

	# row_ptr = L + i*n*8
	movq	%r8, %rax
	imulq	%rdi, %rax
	shlq	$3, %rax
	addq	%rsi, %rax
	movq	%rax, %r11

	# scalar accumulator
	vxorpd	%xmm0, %xmm0, %xmm0
	# vector accumulator
	vxorpd	%ymm1, %ymm1, %ymm1

	xorl	%r10d, %r10d		# j = 0
	movq	%r9, %rbx
	subq	$4, %rbx		# rbx = len - 4
	jl	.Lscalar_loop		# len < 4 => scalar only

.Lvec_loop:
	cmpq	%rbx, %r10
	jg	.Lvec_end		# j > len-4 => done with vectors

	vmovupd	(%r11), %ymm2
	leaq	(%rdx,%r10,8), %rax
	vmovupd	(%rax), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	addq	$32, %r11		# advance L row by 4 doubles
	addq	$4, %r10
	jmp	.Lvec_loop

.Lvec_end:
	# reduce ymm1 to a single double and add to xmm0
	vperm2f128	$0x01, %ymm1, %ymm1, %ymm2
	vaddpd		%ymm2, %ymm1, %ymm1
	vextractf128	$0, %ymm1, %xmm2
	vhaddpd		%xmm2, %xmm2, %xmm2
	vaddsd		%xmm2, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%r9, %r10
	jge	.Lstore

	vmovsd	(%r11), %xmm2
	leaq	(%rdx,%r10,8), %rax
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	$8, %r11
	incq	%r10
	jmp	.Lscalar_loop

.Lstore:
	leaq	(%rcx,%r8,8), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r8
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
