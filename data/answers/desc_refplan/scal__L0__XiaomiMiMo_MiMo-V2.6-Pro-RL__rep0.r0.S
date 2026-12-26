	.text
	.globl scal
	.type scal, @function
scal:
	# SysV: n -> rdi, x -> rsi, a -> xmm0
	# Broadcast a into all four 64-bit lanes of ymm0.
	# (The low lane of xmm0/xmm0's original value is untouched by vbroadcastsd,
	#  so xmm0 still holds a for the scalar tail.)
	vbroadcastsd	%xmm0, %ymm0

	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3  (end of the vector part)

	# ---- vector part: 4 doubles per iteration ----
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	#      *= a
	vmovupd	%ymm1, (%rsi,%rcx,8)	# store back
	addq	$4, %rcx
	jmp	.Lvec

	# ---- scalar tail: remaining 0..3 elements ----
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
