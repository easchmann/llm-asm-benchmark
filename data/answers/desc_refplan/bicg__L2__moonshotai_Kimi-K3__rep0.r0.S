	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r = 8(%rsp)
bicg:
	movq	8(%rsp), %r10		# r10 = r
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector width limit)

	# ---- clear s[0..m-1] (undefined on entry) ----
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
	jge	.Lrow_entry
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

.Lrow_entry:
	testq	%rsi, %rsi
	jle	.Ldone

	# ---- one iteration per row i of A ----
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# dot-product accumulator (q[i])
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] in all lanes
	xorl	%eax, %eax		# j = 0

.Lrow_vec:
	cmpq	%r11, %rax
	jge	.Lrow_vec_done
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2	# acc += A[i][j..] * p[j..]
	vmulpd	%ymm0, %ymm3, %ymm4	# A[i][j..] * r[i]
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..] += A[i][j..] * r[i]
	addq	$4, %rax
	jmp	.Lrow_vec
.Lrow_vec_done:
	# horizontal sum ymm2 -> low double of xmm2
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lrow_scalar:
	cmpq	%rdi, %rax
	jge	.Lrow_scalar_done
	vmovsd	(%rdx,%rax,8), %xmm0	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2	# acc += A[i][j] * p[j]
	vmulsd	%xmm0, %xmm3, %xmm4	# A[i][j] * r[i]  (xmm3 low = r[i])
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A[i][j] * r[i]
	incq	%rax
	jmp	.Lrow_scalar
.Lrow_scalar_done:
	vmovsd	%xmm2, (%r8)		# q[i] = dot(A[i][:], p)

	leaq	(%rdx,%rdi,8), %rdx	# next row of A (8*m bytes)
	addq	$8, %r10		# next r[i]
	addq	$8, %r8			# next q[i]
	decq	%rsi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
