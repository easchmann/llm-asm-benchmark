	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# System V arguments:
	#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	#   8(%rsp) = r  (7th argument; nothing is pushed, so it stays at 8(%rsp))
	#
	# Register allocation:
	#   rdi  = m                     (kept for the whole function)
	#   rcx  = base of s             (kept for the whole function)
	#   r9   = base of p             (kept for the whole function)
	#   r11  = m & ~3  (length of the vector part in elements)
	#   rdx  = pointer to the current row of A (advances by 8*m per row)
	#   rsi  = number of rows still to do
	#   r10  = &r[i]   (advances by 8 per row)
	#   r8   = &q[i]   (advances by 8 per row)
	#   rax  = column index j
	#
	# Only caller-saved registers are used, so nothing has to be saved.

	vxorps	%ymm0, %ymm0, %ymm0		# zero vector (for clearing s)

	movq	%rdi, %r11
	andq	$-4, %r11			# r11 = m & ~3

	# ---------------------------------------------------------------
	# for (i = 0; i < m; i++) s[i] = 0.0;
	# ---------------------------------------------------------------
	xorl	%eax, %eax
	cmpq	%r11, %rax
	jae	.Lclear_tail
.Lclear_vec:
	vmovups	%ymm0, (%rcx,%rax,8)		# s[j..j+3] = 0
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lclear_vec
.Lclear_tail:
	cmpq	%rdi, %rax
	jae	.Lrows_init
.Lclear_tail_loop:
	movq	$0, (%rcx,%rax,8)		# s[j] = 0.0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lclear_tail_loop

	# ---------------------------------------------------------------
	# main row loop:  n rows
	# ---------------------------------------------------------------
.Lrows_init:
	movq	8(%rsp), %r10			# r10 = &r[0]
	testq	%rsi, %rsi
	jz	.Ldone

	.p2align 4
.Lrow:
	vbroadcastsd (%r10), %ymm3		# r[i] in all 4 lanes
	vxorps	%ymm2, %ymm2, %ymm2		# q accumulator (4 lane sums)

	xorl	%eax, %eax
	cmpq	%r11, %rax
	jae	.Lrow_reduce

	.p2align 4
.Lrow_vec:
	vmovups	(%rdx,%rax,8), %ymm1		# A[i][j .. j+3]
	vmovups	(%r9,%rax,8), %ymm4		# p[j .. j+3]
	vmulpd	%ymm4, %ymm1, %ymm4		# A * p
	vaddpd	%ymm4, %ymm2, %ymm2		# sum += A * p[j..]
	vmulpd	%ymm3, %ymm1, %ymm4		# A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4	# s[j..j+3] + A * r[i]
	vmovups	%ymm4, (%rcx,%rax,8)		# store back
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lrow_vec

.Lrow_reduce:
	# horizontal reduction of ymm2 into the scalar xmm2[0]
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm4		# lane 0+2 , lane 1+3
	vunpckhpd	%xmm4, %xmm4, %xmm5		# xmm5[0] = [1+3]
	vaddsd	%xmm5, %xmm4, %xmm2		# total sum

	cmpq	%rdi, %rax
	jae	.Lrow_end

	.p2align 4
.Lrow_tail:
	vmovsd	(%rdx,%rax,8), %xmm6		# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm6, %xmm7	# A[i][j] * p[j]
	vaddsd	%xmm7, %xmm2, %xmm2		# sum += ...
	vmulsd	%xmm3, %xmm6, %xmm7		# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm7, %xmm7	# s[j] + A[i][j] * r[i]
	vmovsd	%xmm7, (%rcx,%rax,8)		# s[j] = ...
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lrow_tail

.Lrow_end:
	vmovsd	%xmm2, (%r8)			# q[i] = sum
	leaq	(%rdx,%rdi,8), %rdx		# next row of A
	addq	$8, %r8				# &q[i+1]
	addq	$8, %r10			# &r[i+1]
	decq	%rsi
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
