	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   rdi = m
#   rsi = n
#   rdx = A   (advanced row by row)
#   rcx = s
#   r8  = q
#   r9  = p
#   [rsp+8] at entry = r
#
# Register use:
#   r10 = r,  r11 = i,  rax = j,  rbx = inner-loop counter
#   r12 = m*8 (row stride in bytes), r13 = m/4, r14 = m%4
#   ymm0 = A block, ymm1 = q accumulator, ymm2 = broadcast r[i]

bicg:
	movq	8(%rsp), %r10		# r (7th argument, on stack)
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r13
	shrq	$2, %r13		# r13 = number of 4-wide blocks
	movq	%rdi, %r14
	andq	$3, %r14		# r14 = tail element count
	leaq	(,%rdi,8), %r12		# r12 = row stride in bytes

	# ---- s[j] = 0 for j = 0..m-1 ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0
	movq	%r13, %rbx
	testq	%rbx, %rbx
	je	.Lzs_rem
.Lzs_vec:
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	decq	%rbx
	jne	.Lzs_vec
.Lzs_rem:
	movq	%r14, %rbx
	testq	%rbx, %rbx
	je	.Lzs_done
.Lzs_tail:
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	decq	%rbx
	jne	.Lzs_tail
.Lzs_done:

	# ---- for each row i = 0..n-1 ----
	xorl	%r11d, %r11d		# i = 0
	testq	%rsi, %rsi
	je	.Ldone
.Lrow:
	vbroadcastsd (%r10,%r11,8), %ymm2	# ymm2 = r[i] in all 4 lanes
	vxorpd	%ymm1, %ymm1, %ymm1	# q accumulator = 0
	xorl	%eax, %eax		# j = 0

	movq	%r13, %rbx
	testq	%rbx, %rbx
	je	.Lreduce
.Livec:
	vmovupd	(%rdx,%rax,8), %ymm0		# a = A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm3	# a * p[j..j+3]
	vaddpd	%ymm3, %ymm1, %ymm1		# acc += a * p
	vmovupd	(%rcx,%rax,8), %ymm4		# s[j..j+3]
	vmulpd	%ymm2, %ymm0, %ymm5		# a * r[i]
	vaddpd	%ymm5, %ymm4, %ymm4		# s += r[i] * a
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	decq	%rbx
	jne	.Livec

.Lreduce:
	# horizontal sum of ymm1 -> scalar in xmm1[0]
	vextractf128 $1, %ymm1, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1

	movq	%r14, %rbx
	testq	%rbx, %rbx
	je	.Lstore_q
.Lirem:
	vmovsd	(%rdx,%rax,8), %xmm0		# a = A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm3	# a * p[j]
	vaddsd	%xmm3, %xmm1, %xmm1		# acc += a * p
	vmovsd	(%rcx,%rax,8), %xmm4		# s[j]
	vmulsd	%xmm2, %xmm0, %xmm5		# a * r[i]
	vaddsd	%xmm5, %xmm4, %xmm4		# s += r[i] * a
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	decq	%rbx
	jne	.Lirem

.Lstore_q:
	vmovsd	%xmm1, (%r8,%r11,8)		# q[i]
	addq	%r12, %rdx			# advance to next row of A
	incq	%r11
	cmpq	%rsi, %r11
	jb	.Lrow

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
