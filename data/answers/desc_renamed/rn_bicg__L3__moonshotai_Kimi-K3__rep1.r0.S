	.text
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function

# void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
#                    double *h, const double *z, long rows)
#
# Arguments (System V AMD64):
#   rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, [rsp+8] = rows
#
# Computes:
#   g = M   * w : g[i] = sum_j M[j*rows + i] * w[j]   (i = 0..rows-1)
#   h = M^T * z : h[j] = sum_i M[j*rows + i] * z[i]   (j = 0..cols-1)
#
# Strategy: zero g, then make one pass over M column by column.  For each
# column j we broadcast w[j], accumulate g[i] += M[j*rows+i] * w[j] with
# 256-bit vectors, and simultaneously form the dot product of the column
# with z into four vector accumulators, which are reduced into h[j].

fwd_bwd_apply:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	40(%rsp), %r10		# rows (7th argument)
	leaq	(,%r10,8), %r11		# rows * 8 = column stride in bytes
	movq	%r11, %r14
	andq	$-128, %r14		# byte limit for 16-double blocks
	movq	%r11, %r15
	andq	$-32, %r15		# byte limit for 4-double blocks

	# ---- zero g[0..rows-1] ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero4:
	cmpq	%r15, %rax
	jae	.Lzero1
	vmovupd	%ymm0, (%rsi,%rax)
	addq	$32, %rax
	jmp	.Lzero4
.Lzero1:
	cmpq	%r11, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rsi,%rax)
	addq	$8, %rax
	jmp	.Lzero1
.Lzero_done:

	# ---- main loop over columns ----
	movq	%rdx, %r13		# r13 = &M[j*rows]
	xorl	%r12d, %r12d		# r12 = j
.Lcol_loop:
	cmpq	%rcx, %r12
	jge	.Ldone

	vbroadcastsd (%rdi,%r12,8), %ymm15	# all lanes = w[j]
	vxorpd	%ymm0, %ymm0, %ymm0	# dot accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%xmm14, %xmm14, %xmm14	# scalar tail dot accumulator
	xorl	%eax, %eax		# byte offset i*8

	# 16 rows per iteration, 4 independent accumulator chains
.Lrow16:
	cmpq	%r14, %rax
	jae	.Lrow4
	vmovupd	(%r13,%rax), %ymm8
	vmovupd	(%r9,%rax), %ymm12
	vmulpd	%ymm8, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0	# acc0 += m*z
	vmovupd	(%rsi,%rax), %ymm4
	vmulpd	%ymm15, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rax)	# g += m*w[j]

	vmovupd	32(%r13,%rax), %ymm9
	vmovupd	32(%r9,%rax), %ymm12
	vmulpd	%ymm9, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm1, %ymm1
	vmovupd	32(%rsi,%rax), %ymm5
	vmulpd	%ymm15, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5
	vmovupd	%ymm5, 32(%rsi,%rax)

	vmovupd	64(%r13,%rax), %ymm10
	vmovupd	64(%r9,%rax), %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm2, %ymm2
	vmovupd	64(%rsi,%rax), %ymm6
	vmulpd	%ymm15, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6
	vmovupd	%ymm6, 64(%rsi,%rax)

	vmovupd	96(%r13,%rax), %ymm11
	vmovupd	96(%r9,%rax), %ymm12
	vmulpd	%ymm11, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3
	vmovupd	96(%rsi,%rax), %ymm7
	vmulpd	%ymm15, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7
	vmovupd	%ymm7, 96(%rsi,%rax)

	addq	$128, %rax
	jmp	.Lrow16

	# 4 rows per iteration
.Lrow4:
	cmpq	%r15, %rax
	jae	.Lrow1
	vmovupd	(%r13,%rax), %ymm8
	vmovupd	(%r9,%rax), %ymm12
	vmulpd	%ymm8, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0
	vmovupd	(%rsi,%rax), %ymm4
	vmulpd	%ymm15, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rax)
	addq	$32, %rax
	jmp	.Lrow4

	# scalar remainder (rows % 4)
.Lrow1:
	cmpq	%r11, %rax
	jae	.Lreduce
	vmovsd	(%r13,%rax), %xmm8
	vmovsd	(%r9,%rax), %xmm12
	vmulsd	%xmm8, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm14
	vmovsd	(%rsi,%rax), %xmm4
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rax)
	addq	$8, %rax
	jmp	.Lrow1

	# ---- horizontal reduction of the dot product ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm14, %xmm0, %xmm0	# add scalar tail
	vmovsd	%xmm0, (%r8,%r12,8)	# h[j] = column j . z

	addq	%r11, %r13		# advance to next column
	incq	%r12
	jmp	.Lcol_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	fwd_bwd_apply, .-fwd_bwd_apply

	.section	.note.GNU-stack,"",@progbits
