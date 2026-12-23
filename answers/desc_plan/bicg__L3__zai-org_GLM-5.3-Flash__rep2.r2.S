# bicg: q = A * p,  s = A^T * r   (A is n x m, row-major)
# GNU assembler, AT&T syntax, System V ABI, x86-64 Linux
# No calls, no AVX-512; uses AVX (256-bit) for the vector body.
#
# NOTE: the row pointer walks BACKWARD (from the last row to the first)
# in lockstep with the down-counting row index i, so that A row base
# rbp always equals A + i*8*m for the current i.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13

	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 40(%rsp) = r
	mov	%rdi, %rbx		# rbx = m
	mov	%rdx, %rbp		# rbp = A base (will be repointed below)
	mov	%r9,  %r13		# r13 = p
	mov	40(%rsp), %r12		# r12 = r

	mov	%rbx, %r11
	shl	$3, %r11		# r11 = 8*m (row byte stride / total bytes)
	mov	%rbx, %rax
	and	$-4, %rax		# rax = m & ~3
	shl	$3, %rax
	mov	%rax, %r10		# r10 = 8*(m & ~3): vector body byte limit

	# Point rbp at the LAST row of A: A + (n-1)*8*m, so that walking
	# rbp backward in step with the down-counting i keeps row and
	# index paired: rbp == A + i*8*m during iteration with index i.
	mov	%rsi, %rax		# rax = n (rsi still holds n here)
	imul	%r11, %rax		# rax = n * 8m
	add	%rax, %rbp		# rbp = A + n*8m
	sub	%r11, %rbp		# rbp = A + (n-1)*8m

	# ---- Phase A: zero s (m doubles at rcx) ----
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0
	xor	%rax, %rax
.Lzvec:
	cmp	%r10, %rax
	jae	.Lztail
	vmovupd	%ymm0, (%rcx,%rax)	# zero 4 doubles of s
	add	$32, %rax
	jmp	.Lzvec
.Lztail:
	# scalar tail of zeroing: elements m&~3 .. m-1
	cmp	%r11, %rax
	jae	.Lzdone
	vmovsd	%xmm0, (%rcx,%rax)
	add	$8, %rax
	jmp	.Lztail
.Lzdone:

	# ---- Outer loop over rows i = n-1 .. 0 ----
	# rbp == A + i*8m on entry of each iteration
.Louter:
	dec	%rsi			# i = rsi
	js	.Ldone

	vbroadcastsd	(%r12,%rsi,8), %ymm4	# ymm4 = r[i] in all lanes
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = q accumulator (vector part)
	vxorpd	%xmm5, %xmm5, %xmm5	# xmm5 = q tail accumulator
	xor	%rdx, %rdx		# rdx = byte cursor within row / s / p

.Linner:
	cmp	%r10, %rdx
	jae	.Litail
	vmovupd	(%rbp,%rdx), %ymm0	# A row chunk (4 doubles)
	vmovapd	%ymm0, %ymm1		# copy: chunk needed twice
	vmovupd	(%r13,%rdx), %ymm3	# p chunk
	vmulpd	%ymm3, %ymm1, %ymm1	# A*p
	vaddpd	%ymm2, %ymm1, %ymm2	# q partial
	vmulpd	%ymm4, %ymm0, %ymm0	# A*r[i]
	vmovupd	(%rcx,%rdx), %ymm1	# s chunk
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rdx)	# s accumulate
	add	$32, %rdx
	jmp	.Linner

.Litail:
	# scalar tail: elements m&~3 .. m-1
	cmp	%r11, %rdx
	jae	.Lidone
	# s[j] += A[i][j] * r[i]
	vmovsd	(%rbp,%rdx), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0	# low lane of ymm4 == r[i]
	vmovsd	(%rcx,%rdx), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rdx)
	# q_acc += A[i][j] * p[j]
	vmovsd	(%rbp,%rdx), %xmm0
	vmulsd	(%r13,%rdx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	add	$8, %rdx
	jmp	.Litail

.Lidone:
	# horizontal reduction of ymm2 -> low 64 bits of xmm6
	vextractf128	$1, %ymm2, %xmm6	# xmm6 = lanes 2,3
	vaddpd	%xmm2, %xmm6, %xmm6	# [a0+a2, a1+a3]
	vhaddpd	%xmm6, %xmm6, %xmm6	# low lane = full 4-wide sum
	vaddsd	%xmm5, %xmm6, %xmm6	# add scalar tail partial
	vmovsd	%xmm6, (%r8,%rsi,8)	# q[i] = row dot product

	sub	%r11, %rbp		# walk back to the previous row of A
	jmp	.Louter

.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	bicg, .-bicg
