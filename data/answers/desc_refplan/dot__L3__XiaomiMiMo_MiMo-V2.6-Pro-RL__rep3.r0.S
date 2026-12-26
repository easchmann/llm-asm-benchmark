	.file	"dot.S"
	.text

	.globl	dot
	.type	dot, @function
dot:
	# System V: n = rdi, x = rsi, y = rdx, result in xmm0
	# rcx = index i, rax = n & ~3 (end of the vector part)

	# 4-lane accumulator (zeroed; vzeroupper state not required here)
	vxorpd		%ymm0, %ymm0, %ymm0

	movq		%rdi, %rax
	andq		$-4, %rax		# rax = n rounded down to multiple of 4
	xorl		%ecx, %ecx		# i = 0

	# ---- vector part: 4 doubles per iteration -------------------------
.Lvec:
	cmpq		%rax, %rcx
	jae		.Lvec_done
	vmovupd		(%rsi,%rcx,8), %ymm1	# x[i..i+3] (unaligned is fine)
	vmulpd		(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd		%ymm1, %ymm0, %ymm0
	addq		$4, %rcx
	jmp		.Lvec

.Lvec_done:
	# ---- horizontal reduction of ymm0 into the low lane of xmm0 ------
	vextractf128	$1, %ymm0, %xmm1	# upper 4->2 doubles
	vaddpd		%xmm1, %xmm0, %xmm0	# two partial sums
	vunpckhpd	%xmm0, %xmm0, %xmm1	# lane1 duplicated into lane0
	vaddsd		%xmm1, %xmm0, %xmm0	# scalar total in xmm0[0]

	# ---- scalar tail: the remaining n mod 4 elements ------------------
.Lsc:
	cmpq		%rdi, %rcx
	jae		.Ldone
	vmovsd		(%rsi,%rcx,8), %xmm1
	vmulsd		(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	incq		%rcx
	jmp		.Lsc

.Ldone:
	vzeroupper				# only clears bits 255:128; xmm0 kept
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
