	.text
	.globl	atax
	.type	atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#	rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#	rbx = 8*n (row stride bytes, callee-saved), r12 = n4 = n & -4 (callee-saved)
#	rax = running A pointer, r10 = i, r11 = j
atax:
	pushq	%rbx
	pushq	%r12

	movq	%rsi, %rbx
	shlq	$3, %rbx			# rbx = 8*n
	movq	%rsi, %r12
	andq	$-4, %r12			# r12 = n rounded down to a multiple of 4

# ---------------- Phase 1: tmp = A * x ----------------
	xorq	%r10, %r10			# i = 0
	movq	%rdx, %rax			# rax = &A[i*n], advances by rbx per row
.Lp1_row:
	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator = 0
	xorq	%r11, %r11			# j = 0

	cmpq	%r12, %r11			# skip vector loop if n4 == 0
	jae	.Lp1_vec_done
.Lp1_vec:
	vmovupd	(%rax,%r11,8), %ymm1		# A[i*n+j .. i*n+j+3]
	vmulpd	(%rcx,%r11,8), %ymm1, %ymm1	# * x[j .. j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	cmpq	%r12, %r11
	jb	.Lp1_vec
.Lp1_vec_done:

	# horizontal sum of ymm0 -> low element of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rsi, %r11			# scalar tail: j = n4 .. n-1
	jae	.Lp1_tail_done
.Lp1_tail:
	vmovsd	(%rax,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	cmpq	%rsi, %r11
	jb	.Lp1_tail
.Lp1_tail_done:

	vmovsd	%xmm0, (%r9,%r10,8)		# tmp[i] = row dot product
	addq	%rbx, %rax			# advance to next row of A
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lp1_row

# ---------------- Phase 2: y = A^T * tmp ----------------
	xorq	%r11, %r11			# j = 0
	cmpq	%r12, %r11			# skip vector part if n4 == 0
	jae	.Lp2_vec_done
.Lp2_vec_block:
	leaq	(%rdx,%r11,8), %rax		# rax = &A[0*n + j]
	xorq	%r10, %r10			# i = 0
	vxorpd	%ymm0, %ymm0, %ymm0
	cmpq	%rdi, %r10
	jae	.Lp2_vec_inner_done
.Lp2_vec_inner:
	vmovupd	(%rax), %ymm1			# A[i*n+j .. i*n+j+3] (contiguous 32B)
	vbroadcastsd	(%r9,%r10,8), %ymm2	# tmp[i] in all 4 lanes
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	%rbx, %rax			# step down one row
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lp2_vec_inner
.Lp2_vec_inner_done:
	vmovupd	%ymm0, (%r8,%r11,8)		# y[j .. j+3]
	addq	$4, %r11
	cmpq	%r12, %r11
	jb	.Lp2_vec_block
.Lp2_vec_done:

	cmpq	%rsi, %r11			# scalar columns j = n4 .. n-1
	jae	.Lp2_tail_done
.Lp2_tail_col:
	leaq	(%rdx,%r11,8), %rax		# rax = &A[0*n + j]
	xorq	%r10, %r10			# i = 0
	vxorpd	%xmm0, %xmm0, %xmm0
	cmpq	%rdi, %r10
	jae	.Lp2_tail_inner_done
.Lp2_tail_inner:
	vmovsd	(%rax), %xmm1			# A[i*n+j]
	vmulsd	(%r9,%r10,8), %xmm1, %xmm1	# * tmp[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%rbx, %rax
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lp2_tail_inner
.Lp2_tail_inner_done:
	vmovsd	%xmm0, (%r8,%r11,8)		# y[j]
	incq	%r11
	cmpq	%rsi, %r11
	jb	.Lp2_tail_col
.Lp2_tail_done:

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
