	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
	movq	8(%rsp), %r10		# r10 = r
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector column count)

	# ---- zero s[0 .. m-1] ----
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmpq	%r11, %rax
	jge	.Lzero_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rdi, %rax
	jge	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar
.Lzero_done:

	# ---- outer loop over rows i = 0 .. n-1 ----
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = q[i] accumulator
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] splat

	xorl	%eax, %eax		# j = 0
.Lvec:
	cmpq	%r11, %rax
	jge	.Lvec_done
	vmovupd	(%rdx,%rax,8), %ymm4	# ymm4 = A[i][j..j+3]
	vmovupd	(%r9,%rax,8), %ymm5	# ymm5 = p[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# q[i] += A[i][j]*p[j]
	vmulpd	%ymm3, %ymm4, %ymm5	# ymm5 = A[i][j]*r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j] += A[i][j]*r[i]
	addq	$4, %rax
	jmp	.Lvec
.Lvec_done:
	# horizontal sum of ymm2 into xmm2
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# scalar tail for remaining columns
.Lscalar:
	cmpq	%rdi, %rax
	jge	.Lscalar_done
	vmovsd	(%rdx,%rax,8), %xmm4	# xmm4 = A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# q[i] += A[i][j]*p[j]
	vmulsd	%xmm3, %xmm4, %xmm5	# xmm5 = A[i][j]*r[i]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A[i][j]*r[i]
	incq	%rax
	jmp	.Lscalar
.Lscalar_done:
	vmovsd	%xmm2, (%r8)		# store q[i]

	# advance to next row
	leaq	(%rdx,%rdi,8), %rdx	# A += m (next row)
	addq	$8, %r10		# r++
	addq	$8, %r8			# q++
	decq	%rsi
	jne	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
