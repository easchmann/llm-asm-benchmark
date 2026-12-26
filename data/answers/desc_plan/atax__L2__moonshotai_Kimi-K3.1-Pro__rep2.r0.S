	.text
	.globl atax
	.type atax, @function
atax:
	pushq	%r12
	pushq	%r13

	# r10 = 8*n, the row stride and size of x/y in bytes.
	# r11 = 32*floor(n/4), the end of the four-wide vector portion.
	movq	%rsi, %r10
	shlq	$3, %r10
	movq	%r10, %r11
	andq	$-32, %r11

	# Preserve m for the second computational pass.
	movq	%rdi, %rsi

	# Clear y.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lclear_vector:
	cmpq	%r11, %rax
	jae	.Lclear_tail
	vmovupd	%ymm0, (%r8,%rax)
	addq	$32, %rax
	jmp	.Lclear_vector
.Lclear_tail:
	cmpq	%r10, %rax
	jae	.Lclear_done
	vmovsd	%xmm0, (%r8,%rax)
	addq	$8, %rax
	jmp	.Lclear_tail
.Lclear_done:

	# Compute tmp[i] = dot(A[i,:], x).
	movq	%rdx, %r12
	movq	%r9, %r13
.Ltmp_row:
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0

.Ltmp_vector:
	cmpq	%r11, %rax
	jae	.Ltmp_reduce
	vmovupd	(%r12,%rax), %ymm1
	vmovupd	(%rcx,%rax), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Ltmp_vector

.Ltmp_reduce:
	# Reduce the four vector lanes to one scalar in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltmp_tail:
	cmpq	%r10, %rax
	jae	.Ltmp_store
	vmovsd	(%r12,%rax), %xmm1
	vmulsd	(%rcx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ltmp_tail

.Ltmp_store:
	vmovsd	%xmm0, (%r13)
	addq	%r10, %r12
	addq	$8, %r13
	decq	%rdi
	jne	.Ltmp_row

	# Accumulate y[j] += tmp[i] * A[i,j], row by row.
	movq	%rsi, %rdi
	movq	%rdx, %r12
	movq	%r9, %r13
.Ly_row:
	vbroadcastsd	(%r13), %ymm3
	xorl	%eax, %eax

.Ly_vector:
	cmpq	%r11, %rax
	jae	.Ly_tail
	vmovupd	(%r12,%rax), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%r8,%rax), %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax)
	addq	$32, %rax
	jmp	.Ly_vector

.Ly_tail:
	cmpq	%r10, %rax
	jae	.Ly_row_done
	vmovsd	(%r12,%rax), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r8,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax)
	addq	$8, %rax
	jmp	.Ly_tail

.Ly_row_done:
	addq	%r10, %r12
	addq	$8, %r13
	decq	%rdi
	jne	.Ly_row

	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size atax, .-atax

	.section .note.GNU-stack,"",@progbits
