	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V ABI arguments:
#   rdi = m
#   rsi = n
#   rdx = A  (n x m, row-major)
#   rcx = s  (m elements)
#   r8  = q  (n elements)
#   r9  = p  (m elements)
#   8(%rsp) = r (n elements)   [stack argument, fetched before pushes]
#
# Register use inside:
#   rdi = m
#   rsi = rows remaining
#   rdx = current A row base
#   rcx = s base
#   r8  = &q[i]
#   r9  = p base
#   r10 = &r[i]
#   r11 = vector cutoff in bytes = 8 * (m & ~3)
#   rbx = full row size in bytes = 8 * m
#   rax = current column offset in bytes
#   ymm0 = q dot-product accumulator (xmm0 = scalar tail accumulator)
#   ymm1 = r[i] broadcast (xmm1 low lane = r[i])
#   ymm2/xmm2 = A block
#   ymm3/xmm3 = p block / product A*p
#   ymm4/xmm4 = s block
#   ymm5/xmm5 = product r[i]*A
bicg:
	movq	8(%rsp), %r10		# load argument r before pushing
	pushq	%rbx

	movq	%rdi, %rbx
	shlq	$3, %rbx		# rbx = 8 * m
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m rounded down to multiple of 4
	shlq	$3, %r11		# r11 = 32 * floor(m/4)

	# s[0..m-1] = 0.0 (write only, initial contents undefined)
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lsinit_vec:
	cmpq	%r11, %rax
	jae	.Lsinit_scalar
	vmovupd	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	jmp	.Lsinit_vec
.Lsinit_scalar:
	cmpq	%rbx, %rax
	jae	.Lsinit_done
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Lsinit_scalar
.Lsinit_done:

	testq	%rsi, %rsi
	je	.Lexit

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# q accumulator = 0
	vbroadcastsd (%r10), %ymm1	# ymm1 = {r[i], r[i], r[i], r[i]}
	xorl	%eax, %eax

	# vector part: 4 columns per iteration
.Lcol_vec:
	cmpq	%r11, %rax
	jae	.Lcol_vec_done
	vmovupd	(%rdx,%rax), %ymm2	# A[i][j..j+3]
	vmovupd	(%r9,%rax), %ymm3	# p[j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm3	# A[i][j] * p[j]
	vaddpd	%ymm3, %ymm0, %ymm0	# accumulate dot product
	vmovupd	(%rcx,%rax), %ymm4	# s[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm5	# r[i] * A[i][j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax)	# s[j] += r[i]*A[i][j]
	addq	$32, %rax
	jmp	.Lcol_vec
.Lcol_vec_done:

	# horizontal reduction of ymm0 into xmm0
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# scalar tail: remaining m mod 4 columns
.Lcol_scalar:
	cmpq	%rbx, %rax
	jae	.Lcol_scalar_done
	vmovsd	(%rdx,%rax), %xmm2	# A[i][j]
	vmovsd	(%r9,%rax), %xmm3	# p[j]
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0	# q accumulator += A[i][j]*p[j]
	vmovsd	(%rcx,%rax), %xmm4	# s[j]
	vmulsd	%xmm1, %xmm2, %xmm5	# r[i] * A[i][j] (low lane of ymm1)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax)	# s[j] += r[i]*A[i][j]
	addq	$8, %rax
	jmp	.Lcol_scalar
.Lcol_scalar_done:

	vmovsd	%xmm0, (%r8)		# q[i] = sum_j A[i][j]*p[j]

	addq	%rbx, %rdx		# next row of A
	addq	$8, %r8			# next q[i]
	addq	$8, %r10		# next r[i]
	subq	$1, %rsi
	jne	.Lrow_loop

.Lexit:
	vzeroupper
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
