/* call-id: 486918 */
#
# gesummv -- y = alpha * (A*x) + beta * (B*x)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Per row i:
#     tmp[i] = sum_j A[i][j] * x[j]
#     y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j] * x[j])
#
# System V AMD64 argument mapping:
#     n -> %rdi   alpha -> %xmm0   beta -> %xmm1
#     A -> %rsi   B     -> %rdx    tmp  -> %rcx
#     x -> %r8    y     -> %r9
#
# Instruction set: SSE2 + AVX (VEX only, no FMA3, no AVX2, no AVX-512).
# One row at a time: both dot products of the row are computed together.
# A-row / B-row / x are streamed with unaligned 256-bit loads (no
# alignment is assumed anywhere); the last (n & 3) < 4 elements of every
# row are handled scalar.  If n == 0 the row loop is simply skipped.

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	push	%rbx			# keep row stride in a callee-... no,
					# rbx is callee-saved, so push/pop it
	mov	%rdi, %rbx
	shl	$3, %rbx		# rbx = 8*n = bytes between matrix rows
	mov	%rdi, %r10		# r10 = rows still to do

	.p2align 4
.Lrow:
	# per-row vector accumulators (two per product for ILP)
	vxorpd	%ymm2, %ymm2, %ymm2	# A partial sum #1
	vxorpd	%ymm3, %ymm3, %ymm3	# B partial sum #1
	vxorpd	%ymm4, %ymm4, %ymm4	# A partial sum #2
	vxorpd	%ymm5, %ymm5, %ymm5	# B partial sum #2

	xor	%eax, %eax		# rax = byte offset of current j
					# (reset for every row)

	# number of elements handled with 256-bit ops: n & ~3
	mov	%rdi, %r11
	and	$-4, %r11
	cmp	$8, %r11
	jl	.Lvec_left

	.p2align 4
.Lvec8:					# two 4-wide chunks per iteration
	vmovupd	(%rsi,%rax), %ymm6	# A[i][j..j+3]
	vmulpd	(%r8,%rax), %ymm6, %ymm6	# * x[j..j+3]
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	(%rdx,%rax), %ymm7	# B[i][j..j+3]
	vmulpd	(%r8,%rax), %ymm7, %ymm7	# * x[j..j+3]
	vaddpd	%ymm7, %ymm3, %ymm3

	vmovupd	32(%rsi,%rax), %ymm6
	vmulpd	32(%r8,%rax), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	32(%rdx,%rax), %ymm7
	vmulpd	32(%r8,%rax), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5

	add	$64, %rax
	sub	$8, %r11
	cmp	$8, %r11
	jge	.Lvec8

.Lvec_left:				# 0 or 4 elements left of the
	test	%r11, %r11		# 4-wide part
	jz	.Ltail_prep
	vmovupd	(%rsi,%rax), %ymm6
	vmulpd	(%r8,%rax), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	(%rdx,%rax), %ymm7
	vmulpd	(%r8,%rax), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	add	$32, %rax

.Ltail_prep:
	# scalar accumulators for the at most 3 tail elements
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	mov	%rdi, %r11
	and	$3, %r11		# tail element count (n & 3)
	jz	.Lreduce

	.p2align 4
.Ltail:
	vmovsd	(%rsi,%rax), %xmm9	# A[i][j]
	vmulsd	(%r8,%rax), %xmm9, %xmm9	# * x[j]
	vaddsd	%xmm9, %xmm6, %xmm6
	vmovsd	(%rdx,%rax), %xmm9	# B[i][j]
	vmulsd	(%r8,%rax), %xmm9, %xmm9	# * x[j]
	vaddsd	%xmm9, %xmm7, %xmm7
	add	$8, %rax
	dec	%r11
	jnz	.Ltail

.Lreduce:
	# merge the two 4-lane partials of each product and reduce
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3
	vextractf128 $1, %ymm2, %xmm9
	vaddpd	%xmm9, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	# both lanes = sum over A-row part
	vaddsd	%xmm6, %xmm2, %xmm2	# + scalar tail  -> full sumA
	vextractf128 $1, %ymm3, %xmm9
	vaddpd	%xmm9, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3	# both lanes = sum over B-row part
	vaddsd	%xmm7, %xmm3, %xmm3	# + scalar tail  -> full sumB

	vmovsd	%xmm2, (%rcx)		# tmp[i] = sumA
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * sumA
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * sumB
	vaddsd	%xmm3, %xmm2, %xmm2	# y[i] = alpha*sumA + beta*sumB
	vmovsd	%xmm2, (%r9)

	add	%rbx, %rsi		# A row pointer  -> next row
	add	%rbx, %rdx		# B row pointer  -> next row
	add	$8, %rcx		# next tmp element
	add	$8, %r9			# next y element
	dec	%r10
	jnz	.Lrow

	vzeroupper
	pop	%rbx
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
