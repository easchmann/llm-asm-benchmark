	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# R10 = row stride in bytes, R11 = number of rows remaining.
	movq	%rdi, %r10
	salq	$3, %r10
	movq	%rdi, %r11

	# RAX = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# Replicate alpha and beta, while retaining them in the low lanes.
	vmovddup	%xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0
	vmovddup	%xmm1, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2       # A dot-product accumulator
	vxorpd	%ymm3, %ymm3, %ymm3       # B dot-product accumulator
	xorl	%ecx, %ecx                # j = 0

	testq	%rax, %rax
	je	.Lvector_done

.Lvector_loop:
	vmovupd	(%r8,%rcx,8), %ymm4       # x[j..j+3]

	vmovupd	(%rsi,%rcx,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%rcx,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector_loop

.Lvector_done:
	# Reduce the A accumulator to one scalar in the low lane of XMM2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the B accumulator to one scalar in the low lane of XMM3.
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	# Handle the remaining n mod 4 columns.
	cmpq	%rdi, %rcx
	jae	.Ltail_done

.Lscalar_tail:
	vmovsd	(%r8,%rcx,8), %xmm4

	vmovsd	(%rsi,%rcx,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%rcx,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_tail

.Ltail_done:
	# y[i] = alpha * dot(A[i], x) + beta * dot(B[i], x).
	vmulsd	%xmm2, %xmm0, %xmm4
	vmulsd	%xmm3, %xmm1, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)

	addq	%r10, %rsi
	addq	%r10, %rdx
	addq	$8, %r9
	decq	%r11
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
