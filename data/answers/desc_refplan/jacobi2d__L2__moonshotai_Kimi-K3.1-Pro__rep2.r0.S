	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.p2align 4
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	# Convert the time-step count to A->B and B->A half-steps.
	addq	%rdi, %rdi

	# Keep n-1 in rsi.  It is the exclusive interior row/column bound,
	# and 8 + 8*rsi is still the original row stride 8*n.
	decq	%rsi

	# Vector loop bound: 1 + ((n-2) & -4).
	leaq	-1(%rsi), %rax
	andq	$-4, %rax
	incq	%rax

	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf_step:
	# Source rows 1, 0, and 2, and destination row 1.
	leaq	8(%rdx,%rsi,8), %r10
	movq	%rdx, %rbx
	leaq	8(%r10,%rsi,8), %r12
	leaq	8(%rcx,%rsi,8), %r11

	movq	$1, %r8

.Lrow_loop:
	movq	$1, %r9

.Lvector_test:
	cmpq	%rax, %r9
	jge	.Lscalar_test

	# centre + left + right + row i+1 + row i-1
	vmovupd	(%r10,%r9,8), %ymm0
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rsi, %r9
	jge	.Lrow_done

	# Use the same addition order as the vector loop.
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	jmp	.Lscalar_test

.Lrow_done:
	# Advance all four pointers by the original 8*n-byte row stride.
	leaq	8(%r10,%rsi,8), %r10
	leaq	8(%rbx,%rsi,8), %rbx
	leaq	8(%r12,%rsi,8), %r12
	leaq	8(%r11,%rsi,8), %r11

	incq	%r8
	cmpq	%rsi, %r8
	jl	.Lrow_loop

	# The next half-step reads the array just written.
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
