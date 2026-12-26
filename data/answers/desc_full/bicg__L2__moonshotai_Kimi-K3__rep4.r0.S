# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 args:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
#
# q[i] = sum_j A[i*m+j] * p[j]          (q = A*p)
# s[j] = sum_i A[i*m+j] * r[i]          (s = A^T*r)

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		# r10 = r (7th argument, on stack)
	pushq	%rbx
	pushq	%r12

	#------------------------------------------------------------
	# q = A * p
	#------------------------------------------------------------
	xorq	%rax, %rax		# i = 0
.Lq_row:
	cmpq	%rsi, %rax
	jge	.Lq_done
	movq	%rax, %r11
	imulq	%rdi, %r11
	leaq	(%rdx,%r11,8), %r11	# r11 = &A[i*m]

	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator
	xorq	%rbx, %rbx		# j = 0
	movq	%rdi, %r12
	andq	$-4, %r12		# bound: largest multiple of 4 <= m
.Lq_vec:
	cmpq	%r12, %rbx
	jge	.Lq_hsum
	vmovupd	(%r11,%rbx,8), %ymm1
	vmulpd	(%r9,%rbx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rbx
	jmp	.Lq_vec
.Lq_hsum:				# horizontal sum of ymm0 -> xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lq_tail:				# remaining (m % 4) elements
	cmpq	%rdi, %rbx
	jge	.Lq_store
	vmovsd	(%r11,%rbx,8), %xmm1
	vmulsd	(%r9,%rbx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rbx
	jmp	.Lq_tail
.Lq_store:
	vmovsd	%xmm0, (%r8,%rax,8)	# q[i] = dot(row i, p)
	incq	%rax
	jmp	.Lq_row
.Lq_done:

	#------------------------------------------------------------
	# s = 0
	#------------------------------------------------------------
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rbx, %rbx		# j = 0
	movq	%rdi, %r12
	andq	$-4, %r12
.Ls_zero_vec:
	cmpq	%r12, %rbx
	jge	.Ls_zero_tail
	vmovupd	%ymm0, (%rcx,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_zero_vec
.Ls_zero_tail:
	cmpq	%rdi, %rbx
	jge	.Ls_zero_done
	vmovsd	%xmm0, (%rcx,%rbx,8)
	incq	%rbx
	jmp	.Ls_zero_tail
.Ls_zero_done:

	#------------------------------------------------------------
	# s = A^T * r, accumulated row by row: s += r[i] * A[i,:]
	#------------------------------------------------------------
	xorq	%rax, %rax		# i = 0
.Ls_row:
	cmpq	%rsi, %rax
	jge	.Ls_done
	movq	%rax, %r11
	imulq	%rdi, %r11
	leaq	(%rdx,%r11,8), %r11	# r11 = &A[i*m]

	vbroadcastsd (%r10,%rax,8), %ymm1	# r[i] in all lanes

	xorq	%rbx, %rbx		# j = 0
	movq	%rdi, %r12
	andq	$-4, %r12
.Ls_vec:
	cmpq	%r12, %rbx
	jge	.Ls_tail
	vmovupd	(%r11,%rbx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rcx,%rbx,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_vec
.Ls_tail:				# remaining (m % 4) elements
	cmpq	%rdi, %rbx
	jge	.Ls_next
	vmovsd	(%r11,%rbx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rcx,%rbx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rbx,8)
	incq	%rbx
	jmp	.Ls_tail
.Ls_next:
	incq	%rax
	jmp	.Ls_row
.Ls_done:

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
