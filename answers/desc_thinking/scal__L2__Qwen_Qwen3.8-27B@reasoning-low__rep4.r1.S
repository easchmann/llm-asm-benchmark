	.globl	scal
	.type	scal, @function

scal:
	# Arguments (System V AMD64 ABI):
	#   rdi  = n
	#   xmm0 = a (double)
	#   rsi  = x (double*)
	#
	# Strategy:
	#   1. Broadcast scalar a into a YMM register (4 lanes).
	#   2. Main loop: process 4 doubles at a time with 256-bit ops.
	#   3. Remainder: process remaining 0-3 doubles with scalar SSE.

	# Store a in the red zone so we can broadcast from memory
	movsd	%xmm0, -8(%rsp)

	# Broadcast a to all four lanes of ymm1
	vbroadcastsd	-8(%rsp), %ymm1

	# rdx = n / 4  (number of 4-element vector iterations)
	# rcx = n % 4  (number of scalar remainder elements)
	mov	%rdi, %rdx
	shr	$2, %rdx
	mov	%rdi, %rcx
	and	$3, %rcx

	# --- Main loop: 4 doubles per iteration ---
	.Lmain_loop:
	jmp	*.Lmain_done
	.Lmain_body:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	add	$32, %rsi
	dec	%rdx
	jnz	.Lmain_body
	.Lmain_done:

	# --- Remainder loop: one double at a time ---
	.Lrem_loop:
	jmp	*.Lrem_done
	.Lrem_body:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	add	$8, %rsi
	dec	%rcx
	jnz	.Lrem_body
	.Lrem_done:

	ret

	.size	scal, .-scal
