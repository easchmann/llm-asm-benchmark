/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r on stack.
 *  s = A^T * r   (m elements)
 *  q = A   * p   (n elements)
 */
	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		# r10 = r (7th argument)

	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector bound)

	/* ---- clear s (contents undefined on entry) ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0
.Lclear_vec:
	cmpq	%r11, %rax
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jge	.Lrows
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

	/* ---- row loop: rdx = current row, r10 = &r[i], r8 = &q[i],
	        rsi = rows remaining ---- */
.Lrows:
	vxorpd	%ymm2, %ymm2, %ymm2	# dot product accumulator
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] in all 4 lanes
	xorl	%eax, %eax		# j = 0

.Lvec:
	cmpq	%r11, %rax
	jge	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm1	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm1, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2	# acc += A*p
	vmulpd	%ymm3, %ymm1, %ymm4	# A*r[i]
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..j+3] += A*r[i]
	addq	$4, %rax
	jmp	.Lvec

.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	# xmm2 low lane = total so far

.Lscalar:
	cmpq	%rdi, %rax
	jge	.Lrow_done
	vmovsd	(%rdx,%rax,8), %xmm1	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm1, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	# acc += A[i][j]*p[j]
	vmulsd	%xmm3, %xmm1, %xmm4	# A[i][j]*r[i] (low lane of xmm3)
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A[i][j]*r[i]
	incq	%rax
	jmp	.Lscalar

.Lrow_done:
	vmovsd	%xmm2, (%r8)		# q[i] = dot(row, p)
	lea	(%rdx,%rax,8), %rdx	# advance row by 8*m (rax == m here)
	addq	$8, %r10		# r++
	addq	$8, %r8			# q++
	decq	%rsi
	jne	.Lrows

	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
