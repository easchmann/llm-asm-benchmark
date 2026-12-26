	.text
	.globl	gemver
	.type	gemver, @function
	.p2align	4
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Stack arguments, adjusted for the five pushes and return address.
	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %rbx		# y
	movq	72(%rsp), %r12		# z

	# r15 = n rounded down to a multiple of four.
	movq	%rdi, %r15
	andq	$-4, %r15

	# A += u1 * v1^T + u2 * v2^T.
	movq	%rsi, %r13		# current row of A
	xorl	%r14d, %r14d		# i = 0
.Lupdate_a_rows:
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i]
	xorl	%eax, %eax			# j = 0

	cmpq	%r15, %rax
	jae	.Lupdate_a_tail
.Lupdate_a_vector:
	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4		# u1[i] * v1[j..j+3]
	vmovupd	(%r13,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	(%r9,%rax,8), %ymm6
	vmulpd	%ymm3, %ymm6, %ymm6		# u2[i] * v2[j..j+3]
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lupdate_a_vector

.Lupdate_a_tail:
	cmpq	%rdi, %rax
	jae	.Lupdate_a_next_row
.Lupdate_a_scalar:
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lupdate_a_scalar

.Lupdate_a_next_row:
	incq	%r14
	leaq	(%r13,%rdi,8), %r13
	cmpq	%rdi, %r14
	jb	.Lupdate_a_rows

	# x[c] += beta * y[r] * A[r][c], processing A one row at a time.
	movq	%rsi, %r13
	xorl	%r14d, %r14d		# r = 0
.Lupdate_x_rows:
	vmovsd	(%rbx,%r14,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2		# beta * y[r]
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax			# c = 0

	cmpq	%r15, %rax
	jae	.Lupdate_x_tail
.Lupdate_x_vector:
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r11,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lupdate_x_vector

.Lupdate_x_tail:
	cmpq	%rdi, %rax
	jae	.Lupdate_x_next_row
.Lupdate_x_scalar:
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r11,%rax,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lupdate_x_scalar

.Lupdate_x_next_row:
	incq	%r14
	leaq	(%r13,%rdi,8), %r13
	cmpq	%rdi, %r14
	jb	.Lupdate_x_rows

	# x += z.
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Ladd_z_tail
.Ladd_z_vector:
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Ladd_z_vector

.Ladd_z_tail:
	cmpq	%rdi, %rax
	jae	.Ladd_z_done
.Ladd_z_scalar:
	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ladd_z_scalar

.Ladd_z_done:
	# For each row, form dot(A[row], x), then w[row] += alpha * dot.
	movq	%rsi, %r13
	xorl	%r14d, %r14d		# i = 0
.Lupdate_w_rows:
	vxorpd	%ymm2, %ymm2, %ymm2	# four-lane dot-product accumulator
	xorl	%eax, %eax			# j = 0

	cmpq	%r15, %rax
	jae	.Ldot_reduce
.Ldot_vector:
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Ldot_vector

.Ldot_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	cmpq	%rdi, %rax
	jae	.Ldot_done
.Ldot_scalar:
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%r11,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ldot_scalar

.Ldot_done:
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * dot
	vmovsd	(%r10,%r14,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)

	incq	%r14
	leaq	(%r13,%rdi,8), %r13
	cmpq	%rdi, %r14
	jb	.Lupdate_w_rows

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
