	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
#
# Register map after prologue:
#   rbx = m          r12 = n          r13 = A base
#   r14 = s          r15 = q          r9  = p
#   r10 = r          r11 = m & -4     rsi = 8*m (row stride, bytes)
#   r8  = rowptr (A + 8*i*m)         rax = i
#   rcx = j
#   ymm0 = zero      ymm1 = r[i] broadcast (low lane = scalar r[i])
#   ymm2 = q vector partial sums      xmm3 = q scalar remainder sum
#   ymm4 = A element(s)              ymm5/6/7 = scratch

bicg:
	movq	8(%rsp), %r10		# r (7th arg), load BEFORE pushing
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rbx = m
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r13		# r13 = A
	movq	%rcx, %r14		# r14 = s
	movq	%r8,  %r15		# r15 = q
					# r9 = p, r10 = r (kept)

	movq	%rbx, %r11
	andq	$-4, %r11		# r11 = m & -4 = vector bound
	leaq	0(,%rbx,8), %rsi	# rsi = 8*m row stride in bytes
	movq	%r13, %r8		# r8 = rowptr = &A[0][0]

	vxorpd	%ymm0, %ymm0, %ymm0	# zero vector

# ---- Phase 1: s[0..m-1] = 0.0 ----
	xorl	%ecx, %ecx		# j = 0
.Lzero_vec:
	cmpq	%r11, %rcx
	jge	.Lzero_scalar
	vmovupd	%ymm0, (%r14,%rcx,8)
	addq	$4, %rcx
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rbx, %rcx
	jge	.Louter_init
	vmovsd	%xmm0, (%r14,%rcx,8)
	incq	%rcx
	jmp	.Lzero_scalar

# ---- Phase 2: fused pass over rows ----
.Louter_init:
	xorl	%eax, %eax		# i = 0
.Louter:
	cmpq	%r12, %rax		# i < n ?
	jge	.Ldone

	vbroadcastsd (%r10,%rax,8), %ymm1	# ymm1 = r[i] x4
	vxorpd	%ymm2, %ymm2, %ymm2	# q vector partial sums = 0
	vxorpd	%xmm3, %xmm3, %xmm3	# q scalar remainder sum = 0
	xorl	%ecx, %ecx		# j = 0

.Linner_vec:
	cmpq	%r11, %rcx		# j < m4 ?
	jge	.Linner_scalar
	vmovupd	(%r8,%rcx,8), %ymm4	# A[i][j..j+3]
	vmulpd	%ymm1, %ymm4, %ymm5	# r[i]*A
	vmovupd	(%r14,%rcx,8), %ymm6	# s[j..j+3]
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r14,%rcx,8)	# s[j..j+3] += r[i]*A
	vmovupd	(%r9,%rcx,8), %ymm7	# p[j..j+3]
	vmulpd	%ymm4, %ymm7, %ymm7	# A*p
	vaddpd	%ymm7, %ymm2, %ymm2	# q partial sums += A*p
	addq	$4, %rcx
	jmp	.Linner_vec

.Linner_scalar:
	cmpq	%rbx, %rcx		# j < m ?
	jge	.Lreduce
	vmovsd	(%r8,%rcx,8), %xmm4	# A[i][j]
	vmulsd	%xmm1, %xmm4, %xmm5	# r[i]*A (xmm1 low lane = r[i])
	vmovsd	(%r14,%rcx,8), %xmm6	# s[j]
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r14,%rcx,8)	# s[j] += r[i]*A
	vmovsd	(%r9,%rcx,8), %xmm6	# p[j]
	vmulsd	%xmm4, %xmm6, %xmm6	# A*p
	vaddsd	%xmm6, %xmm3, %xmm3	# scalar q sum += A*p
	incq	%rcx
	jmp	.Linner_scalar

.Lreduce:
	vextractf128 $1, %ymm2, %xmm4	# high half: lanes 2,3
	vaddpd	%xmm4, %xmm2, %xmm2	# lane0 = L0+L2, lane1 = L1+L3
	vunpckhpd %xmm2, %xmm2, %xmm5	# lane1 -> lane0
	vaddsd	%xmm5, %xmm2, %xmm2	# total vector sum in lane 0
	vaddsd	%xmm3, %xmm2, %xmm2	# + scalar remainder sum
	vmovsd	%xmm2, (%r15,%rax,8)	# q[i]

	addq	%rsi, %r8		# rowptr += 8*m (next row)
	incq	%rax
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
