	.text
	.globl mvt
	.type mvt, @function

mvt:
	mov		%rdi, %rax
	and		$-4, %rax
	mov		$0, %r10
	mov		%r9, %r12

.row_loop:
	cmp		%rdi, %r10
	jge		.end_loop

	# y_2[i]
	lea		(%r8, %r10, 8), %r11
	movsd	(%r11), %xmm6
	vbroadcastsd	%xmm6, %ymm3

	vxorps	%ymm2, %ymm2, %ymm2

	mov		$0, %r11

.vect_loop:
	cmp		%rax, %r11
	jge		.vect_loop_end

	mov		%r11, %r13
	shl		$3, %r13

	lea		(%r12, %r13), %r14
	vmovupd	(%r14), %ymm4

	vmovupd	(%rcx, %r13), %ymm5

	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rdx, %r13), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx, %r13)

	add		$4, %r11
	jmp		.vect_loop

.vect_loop_end:
	# Reduce ymm2 = [a, b, c, d] to scalar sum
	vextractf128	$0, %ymm2, %xmm0   # xmm0 = [a, b]
	vextractf128	$1, %ymm2, %xmm1   # xmm1 = [c, d]
	vaddpd	%xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]

	# Reduce [a+c, b+d] to scalar
	# Get high 64 bits of xmm0
	movdqa	%xmm0, %xmm1
	psrldq	$8, %xmm1              # xmm1 = [0, 0, 0, b+d]
	vmovlpd	%xmm1, %xmm2            # xmm2 = [b+d, ...]
	vmovlpd	%xmm0, %xmm1            # xmm1 = [a+c, ...]
	vaddsd	%xmm2, %xmm1, %xmm1     # xmm1 = a+c+b+d

	# Move result to xmm0
	vmovsd	%xmm1, %xmm0

	# Scalar tail
	mov		%rax, %r11

.scal_loop:
	cmp		%rdi, %r11
	jge		.scal_loop_end

	mov		%r11, %r13
	shl		$3, %r13

	lea		(%r12, %r13), %r14
	movsd	(%r14), %xmm1

	movsd	(%rcx, %r13), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0

	vmulsd	%xmm6, %xmm1, %xmm1   # A[i][j] * y_2[i]
	movsd	(%rdx, %r13), %xmm5
	vaddsd	%xmm1, %xmm5, %xmm5
	movsd	%xmm5, (%rdx, %r13)

	add		$1, %r11
	jmp		.scal_loop

.scal_loop_end:
	# x1[i] += sum
	mov		%r10, %r13
	shl		$3, %r13
	movsd	(%rsi, %r13), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	movsd	%xmm1, (%rsi, %r13)

	# Advance row pointer
	mov		%rdi, %rax
	shl		$3, %rax
	add		%rax, %r12

	add		$1, %r10
	jmp		.row_loop

.end_loop:
	vzeroupper
	ret

	.size mvt, .-mvt
