	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
#
# Register use (after prologue, which pushes rbx, r12-r15):
#   rdi = m (setup only)        rbx = row stride in bytes = 8*m
#   rsi = outer loop counter (n .. 1)   r12 = m >> 2 (full 4-double blocks)
#   rdx = current row of A      r13 = m & 3 (tail elements)
#   rcx = base of s             r10 = &r[i] (advances by 8 per row)
#   r8  = &q[i] (advances by 8 per row) r9 = base of p
#   rax, r14, r15 = walking pointers over A row, p, s
#   r11 = inner loop counter
#   ymm0 = r[i] broadcast (xmm0 low lane = scalar r[i])
#   ymm1 = q accumulator (4 partial sums), xmm5 = reduced scalar q[i]
#   ymm2/xmm2 = A elements, ymm3/xmm3 = p elements
#   ymm4/xmm4 = s elements,  ymm5/xmm6 = scratch

bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		# 7th argument: r (entry [rsp+8] + 5 pushes)

	leaq	(,%rdi,8), %rbx		# rbx = 8*m = row stride in bytes
	movq	%rdi, %r12
	shrq	$2, %r12		# r12 = number of 4-double blocks per row
	movq	%rdi, %r13
	andq	$3, %r13		# r13 = tail element count (0..3)

	# ---- Phase 1: s[0..m-1] = 0 (pure output, initial contents undefined)
	movq	%rcx, %rax		# rax = walking pointer over s
	vxorpd	%ymm2, %ymm2, %ymm2	# zero register
	movq	%r12, %r11
	testq	%r11, %r11
	jz	.Lzs_vec_done
.Lzs_vec:
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	subq	$1, %r11
	jnz	.Lzs_vec
.Lzs_vec_done:
	movq	%r13, %r11
	testq	%r11, %r11
	jz	.Lzs_tail_done
.Lzs_tail:
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	subq	$1, %r11
	jnz	.Lzs_tail
.Lzs_tail_done:

	# ---- Phase 2: for each row i: s[j] += r[i]*A[i*m+j], q[i] = A[i,:] . p
.Louter:
	vbroadcastsd (%r10), %ymm0	# ymm0 = (r[i], r[i], r[i], r[i])
	addq	$8, %r10
	vxorpd	%ymm1, %ymm1, %ymm1	# q[i] partial-sum accumulator = 0

	movq	%rdx, %rax		# rax = &A[i*m]
	movq	%r9, %r14		# r14 = &p[0]
	movq	%rcx, %r15		# r15 = &s[0]

	# Vector body: 4 doubles per iteration, j = 0 .. 4*(m>>2)-1
	movq	%r12, %r11
	testq	%r11, %r11
	jz	.Lvec_done
.Lvec:
	vmovupd	(%rax), %ymm2		# ymm2 = A[i][j..j+3]
	vmovupd	(%r14), %ymm3		# ymm3 = p[j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm5	# ymm5 = A * p
	vaddpd	%ymm5, %ymm1, %ymm1	# q partial sums += A * p
	vmulpd	%ymm2, %ymm0, %ymm5	# ymm5 = A * r[i]
	vmovupd	(%r15), %ymm4		# ymm4 = s[j..j+3]
	vaddpd	%ymm5, %ymm4, %ymm4	# s += A * r[i]
	vmovupd	%ymm4, (%r15)
	addq	$32, %rax
	addq	$32, %r14
	addq	$32, %r15
	subq	$1, %r11
	jnz	.Lvec
.Lvec_done:

	# Horizontal reduction: xmm5 = sum of the 4 lanes of ymm1
	vextractf128 $1, %ymm1, %xmm6
	vaddpd	%xmm6, %xmm1, %xmm6	# [lo0+hi0, lo1+hi1]
	vunpckhpd %xmm6, %xmm6, %xmm5	# [lo1+hi1, lo1+hi1]
	vaddsd	%xmm5, %xmm6, %xmm5	# scalar q[i] so far

	# Scalar tail: j = 4*(m>>2) .. m-1 (0..3 elements)
	movq	%r13, %r11
	testq	%r11, %r11
	jz	.Ltail_done
.Ltail:
	vmovsd	(%rax), %xmm2		# xmm2 = A[i][j]
	vmulsd	(%r14), %xmm2, %xmm3	# xmm3 = A * p[j]
	vaddsd	%xmm3, %xmm5, %xmm5	# q[i] += A * p[j]
	vmulsd	%xmm2, %xmm0, %xmm4	# xmm4 = A * r[i]
	vaddsd	(%r15), %xmm4, %xmm4	# s[j] + A * r[i]
	vmovsd	%xmm4, (%r15)
	addq	$8, %rax
	addq	$8, %r14
	addq	$8, %r15
	subq	$1, %r11
	jnz	.Ltail
.Ltail_done:

	vmovsd	%xmm5, (%r8)		# q[i] = dot(A[i,:], p)
	addq	$8, %r8
	addq	%rbx, %rdx		# advance to next row of A
	subq	$1, %rsi
	jnz	.Louter

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
