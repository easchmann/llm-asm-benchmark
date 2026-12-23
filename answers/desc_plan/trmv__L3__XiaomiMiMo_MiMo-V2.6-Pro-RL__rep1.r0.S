	.text
	.globl	trmv
	.type	trmv,@function

	.p2align	4
trmv:
	# System V args: %rdi = n, %rsi = L, %rdx = x, %rcx = y
	# %r8  = row stride in bytes = 8*n
	# %rdi = number of rows still to process (counted down to 0)
	# %rsi = pointer to the first column of the current row of L
	# %rcx = pointer to y(i)
	# %r11 = m = i+1 = number of elements in the current dot product
	movq	%rdi, %r8
	shlq	$3, %r8			# r8 = 8*n
	movl	$1, %r11d		# m = 1 for row 0

	.p2align	4
.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 1
	movq	%rsi, %r9		# walking pointer into the row of L
	movq	%rdx, %rax		# walking pointer into x
	movq	%r11, %r10
	shrq	$3, %r10		# kv = m >> 3 (number of 8-wide chunks)
	jz	.Lvecdone		# rows shorter than 8 elements: all scalar

	.p2align	4
.Lvec:
	vmovupd	(%r9), %ymm2		# L(i, 8k .. 8k+3)
	vmovupd	(%rax), %ymm3		# x(   8k .. 8k+3)
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r9), %ymm2		# L(i, 8k+4 .. 8k+7)
	vmovupd	32(%rax), %ymm3		# x(   8k+4 .. 8k+7)
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$64, %r9
	addq	$64, %rax
	decq	%r10
	jnz	.Lvec

.Lvecdone:
	# horizontal reduction of the two 4-lane accumulators (once per row)
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm0, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	# low lane = sum of ymm0
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm1, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3	# low lane = sum of ymm1
	vaddsd	%xmm3, %xmm2, %xmm6	# xmm6 = total

	movq	%r11, %r10
	andq	$7, %r10		# tail = m & 7 (0 .. 7 elements)
	jz	.Lstore

	.p2align	4
.Ltail:
	vmovsd	(%r9), %xmm4		# L(i, j)
	vmovsd	(%rax), %xmm5		# x(j)
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm6
	addq	$8, %r9
	addq	$8, %rax
	decq	%r10
	jnz	.Ltail

.Lstore:
	vmovsd	%xmm6, (%rcx)		# y(i) = ...

	addq	%r8, %rsi		# next row of L
	addq	$8, %rcx		# next element of y
	addq	$1, %r11		# m = (i+1) + 1
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
