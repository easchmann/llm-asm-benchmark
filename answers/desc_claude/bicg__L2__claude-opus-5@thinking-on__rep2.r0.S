	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
#   s[j] = sum_i A[i*m+j]*r[i]      (length m)
#   q[i] = sum_j A[i*m+j]*p[j]      (length n)
bicg:
	push	%rbx
	push	%r12
	mov	24(%rsp), %r10		# r

	lea	0(,%rdi,8), %rbx	# row stride in bytes = m*8

	# ---------------- s[0..m-1] = 0 ----------------
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%rax, %rax
	mov	%rdi, %r11
	sub	$4, %r11
	js	.Lzero_tail
.Lzero4:
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	cmp	%rax, %r11
	jge	.Lzero4
.Lzero_tail:
	cmp	%rdi, %rax
	jge	.Lzero_done
.Lzero1:
	vmovsd	%xmm0, (%rcx,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jl	.Lzero1
.Lzero_done:

	test	%rsi, %rsi
	jle	.Ldone
	xor	%r11, %r11		# i = 0

	# ---------------- row loop ----------------
.Lrow:
	vbroadcastsd (%r10,%r11,8), %ymm7	# r[i] in all lanes
	vxorpd	%ymm6, %ymm6, %ymm6		# q accumulator A
	vxorpd	%ymm5, %ymm5, %ymm5		# q accumulator B
	xor	%rax, %rax			# j = 0

	mov	%rdi, %r12
	sub	$8, %r12
	js	.Lcol4
.Lcol8:
	vmovupd	(%rdx,%rax,8), %ymm0		# A[i][j..j+3]
	vmovupd	32(%rdx,%rax,8), %ymm1		# A[i][j+4..j+7]
	vmovupd	(%r9,%rax,8), %ymm2		# p[j..j+3]
	vmovupd	32(%r9,%rax,8), %ymm3		# p[j+4..j+7]
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm7, %ymm0		# A*r[i]
	vmulpd	%ymm1, %ymm7, %ymm1
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0
	vaddpd	32(%rcx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm0, (%rcx,%rax,8)
	vmovupd	%ymm1, 32(%rcx,%rax,8)
	add	$8, %rax
	cmp	%rax, %r12
	jge	.Lcol8

.Lcol4:
	vaddpd	%ymm5, %ymm6, %ymm6
	mov	%rdi, %r12
	sub	$4, %r12
	cmp	%rax, %r12
	jl	.Lhsum
	vmovupd	(%rdx,%rax,8), %ymm0
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	%ymm0, %ymm7, %ymm0
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax

.Lhsum:
	vextractf128 $1, %ymm6, %xmm1
	vaddpd	%xmm1, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm1
	vaddsd	%xmm1, %xmm6, %xmm6

	cmp	%rdi, %rax
	jge	.Lstore
.Lcol1:
	vmovsd	(%rdx,%rax,8), %xmm0		# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1	# * p[j]
	vaddsd	%xmm1, %xmm6, %xmm6
	vmulsd	%xmm7, %xmm0, %xmm0		# * r[i]
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jl	.Lcol1

.Lstore:
	vmovsd	%xmm6, (%r8,%r11,8)		# q[i]
	add	%rbx, %rdx			# next row
	add	$1, %r11
	cmp	%rsi, %r11
	jl	.Lrow

.Ldone:
	vzeroupper
	pop	%r12
	pop	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
