	.globl scal
	.type scal, @function

scal:
	# Arguments (System V AMD64):
	#   rdi  = n (long)
	#   xmm0 = a (double)
	#   rsi  = x (double *)

	# Broadcast a into a YMM register (4 copies)
	vpbroadcastsd  %xmm0, %xmm1
	vinserti128    $1, %xmm1, %xmm1, %ymm1

	# rax = n / 4  (number of 32-byte chunks)
	movq	%rdi, %rax
	shrq	$2, %rax

	# --- Main loop: 4 doubles per iteration (AVX) ---
.Lmain:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	decq	%rax
	jnz	.Lmain

	# --- Remainder: handle 0..3 leftover elements ---
	andq	$3, %rdi
	je	.Ldone

	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	je	.Ldone

	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	je	.Ldone

	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
