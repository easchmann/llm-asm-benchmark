# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# Computes s = A^T * r  (m elements) and q = A * p  (n elements).
# A is n x m, row-major: A[i*m + j].
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=stack[0].

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		# r10 -> r

	# ---- clear s: m doubles ----
	movq	%rdi, %rax
	pxor	%xmm0, %xmm0
.Lclear:
	movq	%xmm0, -8(%rcx,%rax,8)
	decq	%rax
	jnz	.Lclear

	# ---- r11 = m & -4 ----
	movq	%rdi, %r11
	andq	$-4, %r11

.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# q[i] accumulator
	vbroadcastsd	(%r10), %ymm3	# r[i] broadcast

	xorq	%rax, %rax		# j = 0
.Lvec:					# vector part: 4 doubles per iter
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i][j..j+3]
	vmovupd	(%r9,%rax,8), %ymm1	# p[j..j+3]
	vmulpd	%ymm1, %ymm0, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2	# qacc += A*p
	vmulpd	%ymm3, %ymm0, %ymm5	# A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..j+3] += A*r[i]
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lvec

	# ---- reduce ymm2 -> low lane of xmm2 ----
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	# ---- scalar tail: j = r11 .. m-1 ----
.Ltail:
	cmpq	%rdi, %rax
	jae	.Ltail_done
	vmovsd	(%rdx,%rax,8), %xmm1	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm1, %xmm4	# A[i][j]*p[j]
	vaddsd	%xmm4, %xmm2, %xmm2	# qacc += A*p
	vmovsd	(%rcx,%rax,8), %xmm5	# s[j]
	vmulsd	%xmm3, %xmm1, %xmm4	# A[i][j]*r[i]
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A*r[i]
	incq	%rax
	jmp	.Ltail
.Ltail_done:

	vmovsd	%xmm2, (%r8)		# q[i] = sum
	leaq	(%rdx,%rdi,8), %rdx	# next A row
	incq	%r10
	incq	%r8
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg
