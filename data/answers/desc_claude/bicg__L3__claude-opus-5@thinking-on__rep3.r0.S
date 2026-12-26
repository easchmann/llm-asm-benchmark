	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
#   s[j] = sum_i A[i*m+j] * r[i]      (m elements)
#   q[i] = sum_j A[i*m+j] * p[j]      (n elements)
bicg:
	movq	8(%rsp), %r10		# r pointer (7th argument)
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r11
	shlq	$3, %r11		# r11 = m*8  (row stride in bytes)
	movq	%r11, %r12
	andq	$-32, %r12		# r12 = bytes handled by 4-wide loops
	movq	%r11, %r13
	andq	$-64, %r13		# r13 = bytes handled by 8-wide loop

# ---- s[0..m-1] = 0 --------------------------------------------------
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero4:
	cmpq	%r12, %rax
	jae	.Lzero1
	vmovupd	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	jmp	.Lzero4
.Lzero1:
	cmpq	%r11, %rax
	jae	.Louter
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Lzero1

# ---- loop over rows i ----------------------------------------------
.Louter:
	vbroadcastsd (%r10), %ymm0	# ymm0 = r[i] in all lanes
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 0 for q[i]
	vxorpd	%ymm5, %ymm5, %ymm5	# accumulator 1 for q[i]
	xorl	%eax, %eax		# byte offset j*8

	testq	%r13, %r13
	jz	.Lchk4

.Lvec8:
	vmovupd	(%rdx,%rax), %ymm2
	vmovupd	32(%rdx,%rax), %ymm6
	vmulpd	(%r9,%rax), %ymm2, %ymm3
	vmulpd	32(%r9,%rax), %ymm6, %ymm7
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm6, %ymm6
	vaddpd	(%rcx,%rax), %ymm2, %ymm2
	vaddpd	32(%rcx,%rax), %ymm6, %ymm6
	vmovupd	%ymm2, (%rcx,%rax)
	vmovupd	%ymm6, 32(%rcx,%rax)
	addq	$64, %rax
	cmpq	%r13, %rax
	jb	.Lvec8

.Lchk4:
	vaddpd	%ymm5, %ymm1, %ymm1
	cmpq	%r12, %rax
	jae	.Lreduce
	# at most one 4-wide block remains
	vmovupd	(%rdx,%rax), %ymm2
	vmulpd	(%r9,%rax), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%rcx,%rax), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax)
	addq	$32, %rax

.Lreduce:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	# xmm1 = partial q[i]

.Ltail:
	cmpq	%r11, %rax
	jae	.Lrowdone
	vmovsd	(%rdx,%rax), %xmm2
	vmulsd	(%r9,%rax), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rcx,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Ltail

.Lrowdone:
	vmovsd	%xmm1, (%r8)		# q[i]
	addq	$8, %r8
	addq	$8, %r10
	addq	%r11, %rdx		# next row of A
	decq	%rsi
	jnz	.Louter

	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
