	.text
	.globl	mvt
	.type	mvt, @function
	.p2align 4
mvt:
	# System V arguments:
	#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (row pointer)
	# Only caller-saved registers are used, nothing is stored on the stack.

	mov	%rdi, %rax
	and	$-4, %rax		# rax = n & ~3 : number of vector columns
	xor	%r10d, %r10d		# r10 = i = 0

.Lrow_loop:
	cmp	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# 4-lane accumulator for row i dot y_1
	vbroadcastsd (%r8,%r10,8), %ymm3	# y_2[i] in all four lanes

	xor	%r11d, %r11d		# r11 = j = 0
	test	%rax, %rax
	jz	.Lscalar		# n < 4: nothing to vectorize

	.p2align 4
.Lvec_loop:
	vmovupd	(%r9,%r11,8), %ymm0	# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm1	# y_1[j..j+3]
	vmulpd	%ymm1, %ymm0, %ymm4	# A * y_1
	vaddpd	%ymm4, %ymm2, %ymm2	# accumulate dot product
	vmovupd	(%rdx,%r11,8), %ymm5	# x2[j..j+3]
	vmulpd	%ymm3, %ymm0, %ymm4	# A * y_2[i]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)	# x2 += A^T * y_2 contribution
	add	$4, %r11
	cmp	%rax, %r11
	jl	.Lvec_loop

	# horizontal reduction of the four partial sums into xmm2[0]
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lscalar:
	# r11 already holds the index of the first remaining column
.Lscalar_loop:
	cmp	%rdi, %r11
	jge	.Lrow_end
	vmovsd	(%r9,%r11,8), %xmm0	# A[i][j]
	vmovsd	(%rcx,%r11,8), %xmm1	# y_1[j]
	vmulsd	%xmm1, %xmm0, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	# dot product tail
	vmovsd	(%rdx,%r11,8), %xmm5	# x2[j]
	vmulsd	%xmm3, %xmm0, %xmm4	# A[i][j] * y_2[i]  (low lane of ymm3)
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)
	inc	%r11
	jmp	.Lscalar_loop

.Lrow_end:
	vmovsd	(%rsi,%r10,8), %xmm1	# x1[i]
	vaddsd	%xmm2, %xmm1, %xmm1	# add row i's contribution
	vmovsd	%xmm1, (%rsi,%r10,8)

	lea	(%r9,%rdi,8), %r9	# row pointer += n doubles
	inc	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
