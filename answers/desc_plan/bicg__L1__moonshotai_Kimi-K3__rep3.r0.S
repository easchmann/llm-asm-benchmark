	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V arguments:
#   rdi = m        (kept: inner bound, row stride)
#   rsi = n        (kept: outer bound)
#   rdx = A        (advanced to current row, += 8*m per row)
#   rcx = s        (fixed base)
#   r8  = q        (fixed base)
#   r9  = p        (fixed base)
#   [rsp+8] = r    (copied to r10 before any push)
#
# Other registers:
#   rbx = m4 = m & -4   (vector bound; only callee-saved reg used)
#   r10 = r base
#   r11 = i (row index)
#   rax = j (column index)
#   ymm0 = A block / r[i]*A block;  zero vector in Phase 1
#   ymm1 = scratch (A*p block, reduction)
#   ymm2 = scalar-tail scratch (xmm2)
#   ymm6 = q[i] accumulator (4 partial sums)
#   ymm7 = r[i] broadcast to all 4 lanes

bicg:
	movq	8(%rsp), %r10			# r base (7th arg, read before push)
	pushq	%rbx
	movq	%rdi, %rbx
	andq	$-4, %rbx			# m4 = m rounded down to multiple of 4

	/* ---- Phase 1: s[0..m-1] = 0 ---- */
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = 0.0
	xorl	%eax, %eax			# j = 0
.Lzero_vec:
	cmpq	%rbx, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)		# s[j..j+3] = 0
	addq	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax,8)		# s[j] = 0
	incq	%rax
	jmp	.Lzero_tail
.Lzero_done:

	/* ---- Phase 2: fused sweep over rows ---- */
	xorl	%r11d, %r11d			# i = 0
.Lrow_loop:
	cmpq	%rsi, %r11
	jae	.Ldone
	vbroadcastsd (%r10,%r11,8), %ymm7	# ymm7 = {r[i],r[i],r[i],r[i]}
	vxorpd	%ymm6, %ymm6, %ymm6		# q[i] accumulator = 0
	xorl	%eax, %eax			# j = 0

.Linner_vec:
	cmpq	%rbx, %rax
	jae	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm0		# ymm0 = A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1	# ymm1 = A*p
	vaddpd	%ymm1, %ymm6, %ymm6		# q accumulator += A*p
	vmulpd	%ymm7, %ymm0, %ymm0		# ymm0 = r[i]*A
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0	# ymm0 += s[j..j+3]
	vmovupd	%ymm0, (%rcx,%rax,8)		# s[j..j+3] = ymm0
	addq	$4, %rax
	jmp	.Linner_vec

.Lreduce:
	# horizontal sum: xmm6[0] = sum of the 4 lanes of ymm6
	vextractf128 $1, %ymm6, %xmm1
	vaddpd	%xmm1, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm1
	vaddsd	%xmm1, %xmm6, %xmm6

.Linner_tail:
	cmpq	%rdi, %rax
	jae	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm0		# xmm0 = A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm2	# xmm2 = A[i][j]*p[j]
	vaddsd	%xmm2, %xmm6, %xmm6		# q[i] += A[i][j]*p[j]
	vmulsd	%xmm7, %xmm0, %xmm0		# xmm0 = A[i][j]*r[i]
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm0	# xmm0 += s[j]
	vmovsd	%xmm0, (%rcx,%rax,8)		# s[j] = xmm0
	incq	%rax
	jmp	.Linner_tail

.Lstore_q:
	vmovsd	%xmm6, (%r8,%r11,8)		# q[i] = dot product
	leaq	(%rdx,%rdi,8), %rdx		# advance A to next row (rdx += 8*m)
	incq	%r11
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	vzeroupper
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
