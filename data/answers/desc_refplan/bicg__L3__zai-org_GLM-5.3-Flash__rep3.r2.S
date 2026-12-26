# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s = A^T * r   (m doubles),  q = A * p   (n doubles)
# A is n x m, row-major: A[i*m + j].
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp+8].

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		# r10 -> r[]

	# r11 = m & ~3  (limit for the 4-wide vector loops)
	movq	%rdi, %r11
	andq	$-4, %r11

	# ---- zero s[0 .. m-1] (initial contents undefined) ----
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear_vec:
	cmpq	%r11, %rax
	jae	.Lclear_tail
	vmovups	%ymm0, (%rcx,%rax,8)	# s[j..j+3] = 0
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_tail:
	cmpq	%rdi, %rax
	jae	.Lclear_done
	movq	%xmm0, (%rcx,%rax,8)	# s[j] = 0
	incq	%rax
	jmp	.Lclear_tail
.Lclear_done:

	# ---- main loop over rows i = 0 .. n-1 ----
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# q[i] dot-product accumulator (4 partials)
	vbroadcastsd	(%r10), %ymm3	# ymm3 = r[i] in all lanes

	xorl	%eax, %eax		# j = 0
.Lvec:
	cmpq	%r11, %rax
	jae	.Lvec_done
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i][j .. j+3]
	vmovupd	(%r9,%rax,8), %ymm1	# p[j .. j+3]
	vmulpd	%ymm1, %ymm0, %ymm4	# A * p
	vaddpd	%ymm4, %ymm2, %ymm2	# acc += A*p
	vmulpd	%ymm3, %ymm0, %ymm5	# A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..j+3] += A*r[i]
	addq	$4, %rax
	jmp	.Lvec
.Lvec_done:

	# ---- horizontal sum of the 4 partial sums in ymm2 ----
	vextractf128	$1, %ymm2, %xmm0	# xmm0 = (p2, p3)
	vaddpd		%xmm0, %xmm2, %xmm2	# xmm2 = (p0+p2, p1+p3)
	vpermilpd	$1, %xmm2, %xmm0	# xmm0 = (p1+p3, p0+p2)
	vaddsd		%xmm0, %xmm2, %xmm2	# xmm2 lane0 = total sum

	# ---- scalar tail: j = (m & ~3) .. m-1 ----
	cmpq	%rdi, %rax
	jae	.Ltail_done
.Ltail:
	vmovsd	(%rdx,%rax,8), %xmm1	# a = A[i][j]
	vmovsd	(%r9,%rax,8), %xmm4	# p[j]
	vmulsd	%xmm4, %xmm1, %xmm4	# a * p[j]
	vaddsd	%xmm4, %xmm2, %xmm2	# acc += a*p[j]
	vmovsd	(%rcx,%rax,8), %xmm5	# s[j]
	vmulsd	%xmm3, %xmm1, %xmm4	# a * r[i]
	vaddsd	%xmm4, %xmm5, %xmm5	# s[j] + a*r[i]
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += a*r[i]
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail
.Ltail_done:

	vmovsd	%xmm2, (%r8)		# q[i] = sum

	leaq	(%rdx,%rdi,8), %rdx	# advance A to next row (8*m bytes)
	addq	$8, %r10		# next r element (advance by 8 bytes)
	addq	$8, %r8			# next q element (advance by 8 bytes)
	decq	%rsi			# --n
	jnz	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg
