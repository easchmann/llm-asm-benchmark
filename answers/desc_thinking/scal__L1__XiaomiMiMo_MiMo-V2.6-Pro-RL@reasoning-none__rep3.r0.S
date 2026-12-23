	.text
	.globl	scal
	.type	scal, @function
scal:
.LFB0:
	# Arguments: n = %rdi, a = %xmm0, x = %rsi

	# Check if AVX is available and n is large enough to benefit
	cmp	$8, %rdi
	jl	.scalar_loop
	# Check for AVX: CPUID/EAX=1, check ECX bit 28
	push	%rbx
	mov	$1, %eax
	cpuid
	pop	%rbx
	test	$1, %ecx              # Check bit 28 of ECX (AVX)
	jz	.scalar_loop

	# Broadcast 'a' to all 4 lanes of ymm1
	vbroadcastsd	%xmm0, %ymm1

	# Compute number of chunks of 4 doubles
	mov	%rdi, %rax
	shr	$2, %rax               # rax = n / 4
	movq	%rax, %rcx

.avx_loop:
	vmovupd	(%rsi), %ymm2        # Load 4 doubles
	vmulpd	%ymm1, %ymm2, %ymm3  # Multiply by a
	vmovupd	%ymm3, (%rsi)        # Store back
	add	$32, %rsi              # Advance pointer
	dec	%rcx
	jnz	.avx_loop

	# Handle remaining elements (n % 4)
	and	$3, %rdi               # rdi = n % 4
	jz	.done

.scalar_loop:
	# Load x[i] into xmm1
	movsd	(%rsi), %xmm1
	# Multiply by a
	mulsd	%xmm0, %xmm1
	# Store back to x[i]
	movsd	%xmm1, (%rsi)
	# Advance pointer
	add	$8, %rsi
	# Decrement counter
	dec	%rdi
	jnz	.scalar_loop

.done:
	ret
