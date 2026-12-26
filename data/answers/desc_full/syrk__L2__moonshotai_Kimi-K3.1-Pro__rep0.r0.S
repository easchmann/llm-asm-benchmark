	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# Arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
#   rdx = C, rcx = A
#
# Callee-saved registers used:
#   r12 = n, r13 = m, r15 = A base
#   rbx = i, rbp = pointer to A row i
#
# Other registers:
#   r8  = pointer to C row i
#   r9  = j
#   r10 = pointer to A row j
#   rax = k

syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rcx, %r15
	movq	%rcx, %rbp
	movq	%rdx, %r8
	xorl	%ebx, %ebx

.Lrow_loop:
	movq	%r15, %r10
	xorl	%r9d, %r9d

.Lcolumn_loop:
	# Four vector accumulators for one dot product.
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	xorl	%eax, %eax

	# Process sixteen doubles per iteration.
.Ldot16_test:
	movq	%r13, %rcx
	subq	%rax, %rcx
	cmpq	$16, %rcx
	jb	.Ldot4_test

	vmovupd	0(%rbp,%rax,8), %ymm6
	vmulpd	0(%r10,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	32(%rbp,%rax,8), %ymm6
	vmulpd	32(%r10,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	vmovupd	64(%rbp,%rax,8), %ymm6
	vmulpd	64(%r10,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	vmovupd	96(%rbp,%rax,8), %ymm6
	vmulpd	96(%r10,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	addq	$16, %rax
	jmp	.Ldot16_test

	# Process the remaining complete groups of four doubles.
.Ldot4_test:
	movq	%r13, %rcx
	subq	%rax, %rcx
	cmpq	$4, %rcx
	jb	.Ldot_reduce

	vmovupd	(%rbp,%rax,8), %ymm6
	vmulpd	(%r10,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Ldot4_test

.Ldot_reduce:
	# Combine the accumulators, then horizontally sum four lanes.
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm2, %ymm2

	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	# Handle zero to three remaining elements.
.Ldot_scalar_test:
	cmpq	%r13, %rax
	jae	.Lstore_element

	vmovsd	(%rbp,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Ldot_scalar_test

.Lstore_element:
	# C[i*n+j] = alpha * dot + beta * C[i*n+j].
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r8,%r9,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r9,8)

	incq	%r9
	leaq	(%r10,%r13,8), %r10
	cmpq	%rbx, %r9
	jle	.Lcolumn_loop

	# Advance to the next row of A and C.
	leaq	(%rbp,%r13,8), %rbp
	leaq	(%r8,%r12,8), %r8
	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
