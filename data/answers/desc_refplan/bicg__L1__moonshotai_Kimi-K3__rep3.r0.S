	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
bicg:
	movq	8(%rsp), %r10		# r10 = r

	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m rounded down to a multiple of 4

	# --- clear s[0..m) ---
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0
1:	cmpq	%r11, %rax
	jge	2f
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	1b
2:	cmpq	%rdi, %rax
	jge	3f
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	2b
3:

	# --- row loop: rsi rows remaining, rdx = current row pointer ---
.Lrowloop:
	testq	%rsi, %rsi
	jle	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# dot-product accumulator
	vbroadcastsd (%r10), %ymm3	# r[i] in all four lanes

	xorl	%eax, %eax		# j = 0
	# vector part: 4 columns at a time
4:	cmpq	%r11, %rax
	jge	5f
	vmovupd	(%rdx,%rax,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%r9,%rax,8), %ymm5	# p[j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# acc += A * p
	vmulpd	%ymm3, %ymm4, %ymm4	# A * r[i]
	vmovupd	(%rcx,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5	# s += A * r[i]
	vmovupd	%ymm5, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	4b
5:
	# horizontal reduction of ymm2 into xmm2 (low qword)
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	# scalar tail
6:	cmpq	%rdi, %rax
	jge	7f
	vmovsd	(%rdx,%rax,8), %xmm4	# A[i][j]
	vmovsd	(%r9,%rax,8), %xmm5	# p[j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# acc += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm4, %xmm4	# A[i][j] * r[i]
	vmovsd	(%rcx,%rax,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5	# s[j] += A[i][j] * r[i]
	vmovsd	%xmm5, (%rcx,%rax,8)
	incq	%rax
	jmp	6b
7:
	vmovsd	%xmm2, (%r8)		# q[i] = dot product

	addq	$8, %r8			# next q element
	addq	$8, %r10		# next r element
	lea	(%rdx,%rdi,8), %rdx	# next row of A (8*m bytes)
	decq	%rsi
	jmp	.Lrowloop

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
