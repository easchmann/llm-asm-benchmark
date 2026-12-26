	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Stack args (after 6 pushes): w, x, y, z
	movq	56(%rsp), %r12		# w
	movq	64(%rsp), %r13		# x
	movq	72(%rsp), %r14		# y
	movq	80(%rsp), %r15		# z

	vbroadcastsd	%xmm0, %ymm14	# alpha
	vbroadcastsd	%xmm1, %ymm15	# beta

	# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	movq	%rdi, %rbx
	shlq	$3, %rbx		# rbx = n * 8 (row stride)
	movq	%rdi, %rbp
	andq	$-4, %rbp		# rbp = n rounded down to multiple of 4

	# ----------------------------------------------------------------
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# ----------------------------------------------------------------
	xorl	%eax, %eax		# i = 0
	movq	%rsi, %r10		# r10 = &A[i*n]
.L1_i:
	cmpq	%rdi, %rax
	jae	.L1_done
	vbroadcastsd	(%rdx,%rax,8), %ymm0	# u1[i]
	vbroadcastsd	(%r8,%rax,8), %ymm1	# u2[i]
	xorl	%r11d, %r11d		# j = 0
.L1_vec:
	cmpq	%rbp, %r11
	jae	.L1_scalar
	vmovupd	(%r10,%r11,8), %ymm2
	vmulpd	(%rcx,%r11,8), %ymm0, %ymm3	# u1[i]*v1[j]
	vmulpd	(%r9,%r11,8), %ymm1, %ymm4	# u2[i]*v2[j]
	vaddpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm6
	vmovupd	%ymm6, (%r10,%r11,8)
	addq	$4, %r11
	jmp	.L1_vec
.L1_scalar:
	cmpq	%rdi, %r11
	jae	.L1_next
	vmovsd	(%rcx,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vaddsd	(%r10,%r11,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%r11,8)
	incq	%r11
	jmp	.L1_scalar
.L1_next:
	addq	%rbx, %r10
	incq	%rax
	jmp	.L1_i
.L1_done:

	# ----------------------------------------------------------------
	# Step 2: x = x + beta*A^T*y + z
	# ----------------------------------------------------------------
	xorl	%r11d, %r11d		# j = 0
.L2_vec:
	cmpq	%rbp, %r11
	jae	.L2_scalar
	vxorpd	%ymm0, %ymm0, %ymm0	# acc = 0
	xorl	%eax, %eax		# i = 0
	movq	%rsi, %r10		# r10 = &A[i*n]
.L2_i:
	cmpq	%rdi, %rax
	jae	.L2_store
	vbroadcastsd	(%r14,%rax,8), %ymm1	# y[i]
	vmulpd	(%r10,%r11,8), %ymm1, %ymm2	# A[i][j..j+3]*y[i]
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rbx, %r10
	incq	%rax
	jmp	.L2_i
.L2_store:
	vmulpd	%ymm15, %ymm0, %ymm0		# beta*acc
	vaddpd	(%r15,%r11,8), %ymm0, %ymm0	# + z[j]
	vaddpd	(%r13,%r11,8), %ymm0, %ymm0	# + x[j]
	vmovupd	%ymm0, (%r13,%r11,8)
	addq	$4, %r11
	jmp	.L2_vec
.L2_scalar:
	cmpq	%rdi, %r11
	jae	.L2_done
	vxorpd	%xmm0, %xmm0, %xmm0	# acc = 0
	xorl	%eax, %eax		# i = 0
	movq	%rsi, %r10
.L2_si:
	cmpq	%rdi, %rax
	jae	.L2_sstore
	vmovsd	(%r10,%r11,8), %xmm1	# A[i][j]
	vmulsd	(%r14,%rax,8), %xmm1, %xmm1	# * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%rbx, %r10
	incq	%rax
	jmp	.L2_si
.L2_sstore:
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	(%r15,%r11,8), %xmm0, %xmm0
	vaddsd	(%r13,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r11,8)
	incq	%r11
	jmp	.L2_scalar
.L2_done:

	# ----------------------------------------------------------------
	# Step 3: w = w + alpha*A*x
	# ----------------------------------------------------------------
	xorl	%eax, %eax		# i = 0
	movq	%rsi, %r10		# r10 = &A[i*n]
.L3_i:
	cmpq	%rdi, %rax
	jae	.Ldone
	vxorpd	%ymm0, %ymm0, %ymm0	# acc = 0
	xorl	%r11d, %r11d		# j = 0
.L3_vec:
	cmpq	%rbp, %r11
	jae	.L3_hsum
	vmovupd	(%r10,%r11,8), %ymm1	# A[i][j..j+3]
	vmulpd	(%r13,%r11,8), %ymm1, %ymm1	# * x[j]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.L3_vec
.L3_hsum:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 = horizontal sum
.L3_scalar:
	cmpq	%rdi, %r11
	jae	.L3_store
	vmovsd	(%r10,%r11,8), %xmm1	# A[i][j]
	vmulsd	(%r13,%r11,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.L3_scalar
.L3_store:
	vmulsd	%xmm14, %xmm0, %xmm0	# alpha * dot
	vaddsd	(%r12,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rax,8)
	addq	%rbx, %r10
	incq	%rax
	jmp	.L3_i

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
