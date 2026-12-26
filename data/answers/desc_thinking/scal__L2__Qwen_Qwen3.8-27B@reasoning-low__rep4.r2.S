	.globl	scal
	.type	scal, @function

scal:
	# Arguments (System V AMD64 ABI):
	#   rdi  = n
	#   xmm0 = a (double)
	#   rsi  = x (double*)

	# Broadcast a to all four lanes of ymm1 (register-only, no red zone)
	vmovddup	%xmm0, %xmm1               # xmm1 = [a, a]
	vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [a, a, a, a]

	# rdx = n / 4
	# rcx = n % 4
	mov	%rdi, %rdx
	shr	$2, %rdx
	mov	%rdi, %rcx
	and	$3, %rcx

	# --- Main loop: 4 doubles per iteration ---
	.Lmain_loop:
	test	%rdx, %rdx
	je	.Lmain_done
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	add	$32, %rsi
	dec	%rdx
	jmp	.Lmain_loop
	.Lmain_done:

	# --- Remainder loop: one double at a time ---
	.Lrem_loop:
	test	%rcx, %rcx
	je	.Lrem_done
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	add	$8, %rsi
	dec	%rcx
	jmp	.Lrem_loop
	.Lrem_done:

	ret

	.size	scal, .-scal
