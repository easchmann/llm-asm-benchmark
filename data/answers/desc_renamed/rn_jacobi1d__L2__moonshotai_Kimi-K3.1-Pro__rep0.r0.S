	.section .rodata
	.p2align 3
.LCthree:
	.double	3.0

	.text
	.globl	avg3_sweeps
	.type	avg3_sweeps, @function
avg3_sweeps:
	# rdi = w, rsi = reps, rdx = u, rcx = len
	# r8 = len - 1, the index of the fixed right boundary.
	leaq	-1(%rcx), %r8
	vbroadcastsd	.LCthree(%rip), %ymm3

.Lround:
	# First sweep: w[i] = (u[i-1] + u[i] + u[i+1]) / 3.
	movl	$1, %eax

.Lw_vector_test:
	# A four-element vector starting at i is valid when i+4 <= len-1.
	leaq	4(%rax), %r10
	cmpq	%r8, %r10
	jg	.Lw_scalar_test

	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)

	addq	$4, %rax
	jmp	.Lw_vector_test

.Lw_scalar_test:
	# Interior elements satisfy i < len-1.
	cmpq	%r8, %rax
	jge	.Lu_begin

	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)

	incq	%rax
	jmp	.Lw_scalar_test

.Lu_begin:
	# Second sweep: u[i] = (w[i-1] + w[i] + w[i+1]) / 3.
	movl	$1, %eax

.Lu_vector_test:
	leaq	4(%rax), %r10
	cmpq	%r8, %r10
	jg	.Lu_scalar_test

	vmovupd	-8(%rdi,%rax,8), %ymm0
	vaddpd	(%rdi,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdi,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lu_vector_test

.Lu_scalar_test:
	cmpq	%r8, %rax
	jge	.Lround_done

	vmovsd	-8(%rdi,%rax,8), %xmm0
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdi,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lu_scalar_test

.Lround_done:
	decq	%rsi
	jnz	.Lround

	vzeroupper
	ret
	.size	avg3_sweeps, .-avg3_sweeps

	.section	.note.GNU-stack,"",@progbits
