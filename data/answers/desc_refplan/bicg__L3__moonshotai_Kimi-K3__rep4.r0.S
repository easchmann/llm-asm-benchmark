	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
# Computes: s = A^T * r  (m elements),  q = A * p  (n elements)
bicg:
	mov	8(%rsp), %r10		# r10 = r pointer
	mov	%rdi, %r11
	and	$-4, %r11		# r11 = m & -4 (vector limit)

	# clear s[0 .. m-1] (its initial contents are undefined)
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%eax, %eax		# j = 0
.Lclearv:
	cmp	%r11, %rax
	jae	.Lclears
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lclearv
.Lclears:
	cmp	%rdi, %rax
	jae	.Lrow
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lclears

	# row loop: rsi = remaining rows, rdx = &A[i][0], r10 = &r[i], r8 = &q[i]
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2		# q[i] accumulator
	vbroadcastsd	(%r10), %ymm3		# ymm3 = r[i] in all lanes
	xor	%eax, %eax			# j = 0
.Lrowvec:
	cmp	%r11, %rax
	jae	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm0		# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1	# A[i][j..]*p[j..]
	vaddpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm0, %ymm1		# A[i][j..]*r[i]
	vaddpd	(%rcx,%rax,8), %ymm1, %ymm1	# s[j..] += ...
	vmovupd	%ymm1, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lrowvec
.Lreduce:
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2		# xmm2 = horizontal sum
.Lrowscalar:
	cmp	%rdi, %rax
	jae	.Lqstore
	vmovsd	(%rdx,%rax,8), %xmm0		# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2		# q[i] += A[i][j]*p[j]
	vmulsd	%xmm3, %xmm0, %xmm1		# A[i][j]*r[i]
	vaddsd	(%rcx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)		# s[j] += ...
	inc	%rax
	jmp	.Lrowscalar
.Lqstore:
	vmovsd	%xmm2, (%r8)			# q[i] = dot(A[i][:], p)
	lea	(%rdx,%rdi,8), %rdx		# advance A by one row (8*m bytes)
	add	$8, %r10
	add	$8, %r8
	dec	%rsi
	jnz	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
