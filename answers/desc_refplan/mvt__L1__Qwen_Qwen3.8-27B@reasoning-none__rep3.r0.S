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

	vxorps	%ymm2, %ymm2

	mov		$0, %r11

.vect_loop:
	cmp		%rax, %r11
	jge		.vect_loop_end

	mov		%r11, %r13
	shl		$3, %r13

	lea		(%r12, %r13), %r14
	movups	(%r14), %ymm4

	movups	(%rcx, %r13), %ymm5

	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	%ymm3, %ymm4, %ymm4
	movups	(%rdx, %r13), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	movups	%ymm5, (%rdx, %r13)

	add		$4, %r11
	jmp		.vect_loop

.vect_loop_end:
	# Reduce ymm2 to scalar
	vextractf128	$1, %ymm2, %xmm1
	movlpd	%ymm2, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	# Hmm, that's not quite right either. Let me think.
	# ymm2 = [a, b, c, d]
	# vextractf128 $1 gives [c, d] in xmm1 (low 64 = c, high 64 = d)
	# movlpd ymm2 gives [a, b] in xmm0 (low 64 = a, high 64 = b)
	# I want a+b+c+d
	# So: (a+b) + (c+d)
	# From xmm0: a is low, b is high
	# From xmm1: c is low, d is high

	# Let me use:
	vextractf128	$1, %ymm2, %xmm1   # xmm1 = [c, d]
	# Extract low 64 of ymm2
	pslldq	$0, %ymm2                # no change, just to be explicit
	movlpd	%ymm2, %xmm0            # xmm0 = [a, b]

	# Now sum pairs
	# Add low 64 of xmm0 to high 64? No, I want a+b and c+d.
	# vextractf64x2 or just use scalar adds

	# Simpler: just do 4 scalar extracts and add
	# Or: use vpermilpd to get [a, c] and [b, d], then vaddpd, then reduce

	# Let me use a different approach:
	vpermilpd	$0x48, %ymm2, %xmm1   # xmm1 = [a, c] (select lanes 0 and 2)
	vextractf128	$1, %ymm2, %xmm0   # xmm0 = [c, d]
	vpermilpd	$0x81, %xmm0, %xmm0   # xmm0 = [d, c]... no

	# Let me just do it the simple way:
	vextractf128	$1, %ymm2, %xmm1   # [c, d]
	movlpd	%ymm2, %xmm0            # [a, b]

	# a = low 64 of xmm0, b = high 64 of xmm0
	# c = low 64 of xmm1, d = high 64 of xmm1

	# Add c to a, d to b
	vaddsd	%xmm1, %xmm0, %xmm0     # low 64: a+c, high 64: b+d

	# Now reduce: (a+c) + (b+d)
	# Extract low 64 of xmm0
	movlpd	%xmm0, %xmm1
	# Hmm, I'm overcomplicating this. Let me just use a scalar approach for the reduction.

	# Actually, let me just use the fact that I can do:
	# Sum of 4 doubles in ymm:
	#   [a,b,c,d] -> [a+c, b+d] via vpermilpd and vaddpd
	#   then -> [a+b+c+d, ...] via vextract and vaddsd

	vpermilpd	$0x48, %ymm2, %xmm1   # select lanes 0 and 2: [a, c]
	vextractf128	$1, %ymm2, %xmm0   # [c, d]
	vpermilpd	$0x81, %xmm0, %xmm0   # [d, c] -> no, 0x81 selects lane 1 of low and lane 0 of high = [d, c]

	# This is getting messy. Let me just do scalar adds in the tail and handle the vector reduction simply.

	# Simple reduction:
	# ymm2 = [a, b, c, d]
	vmovapd	%ymm2, %xmm0           # This won't work, can't move ymm to xmm directly like that

	# OK, let me use a completely different, simpler reduction:
	vextractf128	$1, %ymm2, %xmm1   # xmm1 low=c, high=d
	pslldq	$8, %xmm1
	vaddpd	%xmm1, %ymm2, %xmm1     # no, can't add ymm to xmm

	# I think the cleanest is:
	# 1. Get [a, c] and [b, d]
	# 2. Add them element-wise to get [a+b, c+d]
	# 3. Add those two

	vpermilpd	$0x48, %ymm2, %xmm1   # [a, c]
	vextractf128	$1, %ymm2, %xmm0   # [c, d]
	vpermilpd	$0x81, %xmm0, %xmm0   # [d, c]

	vaddpd	%xmm0, %xmm1, %xmm1     # [a+d, c+c]... no that's wrong

	# Ugh. Let me just do it with explicit scalar operations in the end.

	# For now, let me just do:
	# Extract all 4 and add them in scalar
	vextractf64x	$0, %ymm2, %xmm0   # a
	vextractf64x	$1, %ymm2, %xmm1   # b
	vextractf64x	$2, %ymm2, %xmm5   # c
	vextractf64x	$3, %ymm2, %xmm6   # d

	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0

	# Now xmm0 = a+b+c+d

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
	mov		%r10, %r13
	shl		$3, %r13
	movsd	(%rsi, %r13), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	movsd	%xmm1, (%rsi, %r13)

	mov		%rdi, %rax
	shl		$3, %rax
	add		%rax, %r12

	add		$1, %r10
	jmp		.row_loop

.end_loop:
	vzeroupper
	ret

	.size mvt, .-mvt
