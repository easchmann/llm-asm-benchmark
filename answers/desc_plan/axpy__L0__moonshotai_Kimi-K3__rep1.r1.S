	.text
	.globl	axpy
	.type	axpy, @function
# void axpy(long n /*rdi*/, double a /*xmm0*/, const double *x /*rsi*/, double *y /*rdx*/)
axpy:
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = {a, a, a, a}; dirties YMM state -> vzeroupper before ret
	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = n / 4 (full 4-double blocks)
	shlq	$5, %rcx		# rcx = byte span of vector part = (n/4)*32
	xorl	%eax, %eax		# rax = running byte offset into x and y
	testq	%rcx, %rcx		# xor clobbered the shift's flags; test rcx explicitly
	je	.Ltail			# n < 4: skip vector loop
	.p2align 4
.Lloop:
	vmovupd	(%rsi,%rax), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rax), %ymm1, %ymm1	# ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rax)	# y[i..i+3] = a*x[i..i+3] + y[i..i+3]
	addq	$32, %rax
	cmpq	%rcx, %rax
	jb	.Lloop
.Ltail:
	andq	$3, %rdi		# rdi = n % 4 (elements remaining)
	je	.Ldone
	.p2align 4
.Ltail_loop:
	vmovsd	(%rsi,%rax), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rax), %xmm1, %xmm1	# xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rax)	# y[i] = a*x[i] + y[i]
	addq	$8, %rax
	subq	$1, %rdi
	jne	.Ltail_loop
.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
