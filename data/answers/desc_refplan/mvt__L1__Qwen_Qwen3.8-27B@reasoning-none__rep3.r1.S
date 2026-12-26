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
	movupd	(%r14), %ymm4

	movupd	(%rcx, %r13), %ymm5

	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	%ymm3, %ymm4, %ymm4
	movupd	(%rdx, %r13), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	movupd	%ymm5, (%rdx, %r13)

	add		$4, %r11
	jmp		.vect_loop

.vect_loop_end:
	# Reduce ymm2 = [a, b, c, d] to scalar sum in xmm0
	# a+c, b+d
	vextractf128	$1, %ymm2, %xmm1   # xmm1 = [c, d]
	pslldq	$8, %xmm1              # xmm1 = [d, 0]... wait
	# Let me do it properly:
	# ymm2 = [a, b, c, d]
	# I want a+b+c+d
	#
	# Method:
	# xmm0 = low 128 of ymm2 = [a, b]
	# xmm1 = high 128 of ymm2 = [c, d]
	# sum = a+b+c+d
	# Use: vextractf128 $1, ymm2, xmm1  -> xmm1 = [c,d]
	#       movapd ymm2, xmm0          -> won't work
	#
	# Better:
	# xmm0 = [a, b] from low half
	# Use: vmovlo? No. Let me use:
	#   vextractf128 $0, %ymm2, %xmm0  # [a, b]
	#   vextractf128 $1, %ymm2, %xmm1  # [c, d]
	#   vaddpd %xmm1, %xmm0, %xmm0     # [a+c, b+d]
	#   # Now reduce [a+c, b+d]
	#   vextractf128 $0, %xmm0, %xmm0  # no, it's already xmm
	#   haddpd or just:
	#   movlpd %xmm0, %xmm1            # [a+c]
	#   # no, let me use:
	#   vshufpd $0, %xmm0, %xmm1       # [a+c, a+c]
	#   vextractf128... 

	# Simplest correct approach:
	vextractf128	$0, %ymm2, %xmm0   # xmm0 = [a, b]
	vextractf128	$1, %ymm2, %xmm1   # xmm1 = [c, d]
	vaddpd	%xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]

	# Reduce [a+c, b+d] to (a+c)+(b+d)
	# Get low and high of xmm0
	# Use: vshufpd $1, %xmm0, %xmm1   # [b+d, b+d]
	vshufpd	$1, %xmm0, %xmm1        # xmm1 = [b+d, b+d]
	# Low of xmm0 is a+c, low of xmm1 is b+d
	# We can do: extract low 64 of each
	# Or: use haddpd
	# Or simpler:
	#   movlpd %xmm0, %xmm2   # [a+c]
	#   movlpd %xmm1, %xmm3   # [b+d]  -- but xmm1 low is b+d? No, xmm1 = [b+d, b+d], low is b+d
	# Actually xmm1 low 64 = b+d, xmm0 low 64 = a+c
	# Just add them:
	# Use: pslldq $8 on xmm1 to get [b+d, 0]? No.
	#
	# Let me use:
	#   vextractf128 is for ymm->xmm. For xmm->scalar:
	#   movlpd extracts low 64.
	movlpd	%xmm0, %xmm2            # xmm2 = [a+c, ...] low 64 = a+c
	# For b+d: xmm0 high 64 = b+d
	# pslldq $8 on a copy
	vextractf128	$0, %xmm0, %xmm3   # xmm3 = [a+c, b+d]
	pslldq	$8, %xmm3              # xmm3 = [b+d, 0]
	movlpd	%xmm3, %xmm3            # xmm3 = [b+d]
	vaddsd	%xmm3, %xmm2, %xmm2     # xmm2 = a+c+b+d

	# Move result to xmm0
	vmovsd	%xmm2, %xmm0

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
	vmulpd	%xmm1, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0

	vmulpd	%xmm6, %xmm1, %xmm1   # A[i][j] * y_2[i]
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
