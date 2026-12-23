	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Register use:
#   rbx = m*8                (row length in bytes)
#   r12 = (m & ~3)*8         (vectorizable part of a row, in bytes)
#   r10 = r base pointer
#   r11 = row index i
#   rax = byte offset within row
#   rdx = moving pointer to current row of A
#   ymm0 = A block, ymm1/ymm5 = products, ymm2 = q accumulator,
#   ymm3 = broadcast r[i], ymm4 = s block, ymm6 = zero

bicg:
	movq	8(%rsp), %r10		# load 7th arg (r) BEFORE pushing
	pushq	%rbx
	pushq	%r12

	movq	%rdi, %rbx
	shlq	$3, %rbx		# rbx = m*8

	movq	%rdi, %r12
	andq	$-4, %r12
	shlq	$3, %r12		# r12 = (m & ~3)*8

	# ---- Phase 1: s[0..m-1] = 0.0 ----
	vxorpd	%ymm6, %ymm6, %ymm6
	xorl	%eax, %eax
.Lzero_vec:
	cmpq	%r12, %rax
	jae	.Lzero_scalar
	vmovupd	%ymm6, (%rcx,%rax)
	addq	$32, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rbx, %rax
	jae	.Lzero_done
	vmovsd	%xmm6, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Lzero_scalar
.Lzero_done:

	# ---- Phase 2: for each row i: q[i] = dot(A[i],p); s += A[i]*r[i] ----
	xorl	%r11d, %r11d		# i = 0
.Lrow_loop:
	cmpq	%rsi, %r11
	jae	.Ldone

	vbroadcastsd (%r10,%r11,8), %ymm3	# r[i] in all 4 lanes
	vxorpd	%ymm2, %ymm2, %ymm2		# q accumulator = 0
	xorl	%eax, %eax			# column byte offset = 0

.Lcol_vec:
	cmpq	%r12, %rax
	jae	.Lcol_vec_done
	vmovupd	(%rdx,%rax), %ymm0		# A[i][j..j+3]
	vmulpd	(%r9,%rax), %ymm0, %ymm1	# A[i][j]*p[j]
	vaddpd	%ymm1, %ymm2, %ymm2		# accumulate q
	vmovupd	(%rcx,%rax), %ymm4		# s[j..j+3]
	vmulpd	%ymm3, %ymm0, %ymm5		# A[i][j]*r[i]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax)		# store updated s block
	addq	$32, %rax
	jmp	.Lcol_vec
.Lcol_vec_done:

	# horizontal sum of ymm2 -> low double of xmm2
	vextractf128 $1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	# scalar tail: remaining m mod 4 columns (xmm3 low = r[i])
.Lcol_scalar:
	cmpq	%rbx, %rax
	jae	.Lrow_finish
	vmovsd	(%rdx,%rax), %xmm0		# A[i][j]
	vmulsd	(%r9,%rax), %xmm0, %xmm1	# A[i][j]*p[j]
	vaddsd	%xmm1, %xmm2, %xmm2		# accumulate q
	vmovsd	(%rcx,%rax), %xmm4		# s[j]
	vmulsd	%xmm3, %xmm0, %xmm5		# A[i][j]*r[i]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax)		# store updated s[j]
	addq	$8, %rax
	jmp	.Lcol_scalar
.Lrow_finish:
	vmovsd	%xmm2, (%r8,%r11,8)		# q[i]
	addq	%rbx, %rdx			# advance to next row of A
	incq	%r11
	jmp	.Lrow_loop

.Ldone:
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
