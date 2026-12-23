	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r on stack
bicg:
	movq	8(%rsp), %r10		# r10 = r (7th argument)
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector bound)

	# --- clear s[0..m-1] (contents undefined on entry) ---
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
	jge	.Lclear_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar
.Lclear_done:

	# --- outer loop over rows of A ---
.Lrow:
	testq	%rsi, %rsi
	jle	.Lend			# no rows left: done
	vxorpd	%ymm2, %ymm2, %ymm2	# dot product accumulator
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] in all lanes
	xorl	%eax, %eax		# j = 0

	# vector part: 4 columns per iteration
.Lvec:
	cmpq	%r11, %rax
	jge	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm4	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# acc += A * p
	vmulpd	%ymm4, %ymm3, %ymm5	# A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s += A * r[i]
	addq	$4, %rax
	jmp	.Lvec

	# reduce ymm2 to scalar sum in xmm2
.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# scalar tail
.Lscalar:
	cmpq	%rdi, %rax
	jge	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm4	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# acc += A * p
	vmulsd	%xmm3, %xmm4, %xmm5	# A * r[i]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s += A * r[i]
	incq	%rax
	jmp	.Lscalar

.Lstore_q:
	vmovsd	%xmm2, (%r8)		# q[i] = dot product
	leaq	(%rdx,%rdi,8), %rdx	# advance A by one row (8*m bytes)
	addq	$8, %r8			# advance q
	addq	$8, %r10		# advance r
	decq	%rsi			# one fewer row
	jmp	.Lrow

.Lend:
	vzeroupper
	ret
	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
