	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp (scratch, unused)
	# r8  = x
	# r9  = y

	push	%rbx
	push	%rbp
	push	%r12
	push	%r13

	test	%rdi, %rdi
	jle	.Ldone

	# broadcast alpha and beta
	vbroadcastsd	%xmm0, %ymm14	# not needed as vector, but keep scalars
	vmovapd	%xmm0, %xmm12		# alpha scalar
	vmovapd	%xmm1, %xmm13		# beta scalar

	mov	%rdi, %r10		# n
	mov	%rdi, %r11
	shl	$3, %r11		# row stride in bytes = n*8

	xor	%rbx, %rbx		# i = 0
	mov	%rsi, %r12		# A row ptr
	mov	%rdx, %r13		# B row ptr

.Lrow_loop:
	# accumulators
	vxorpd	%ymm0, %ymm0, %ymm0	# sumA vec
	vxorpd	%ymm1, %ymm1, %ymm1	# sumB vec
	vxorpd	%ymm2, %ymm2, %ymm2	# sumA vec2
	vxorpd	%ymm3, %ymm3, %ymm3	# sumB vec2

	xor	%rbp, %rbp		# j = 0

	# main loop: 8 elements at a time
	mov	%r10, %rax
	and	$-8, %rax		# limit8
	test	%rax, %rax
	jz	.Ltail4_setup

.Lloop8:
	vmovupd	(%r8,%rbp,8), %ymm4
	vmovupd	32(%r8,%rbp,8), %ymm5

	vmovupd	(%r12,%rbp,8), %ymm6
	vmovupd	32(%r12,%rbp,8), %ymm7
	vfmadd231pd	%ymm4, %ymm6, %ymm0
	vfmadd231pd	%ymm5, %ymm7, %ymm2

	vmovupd	(%r13,%rbp,8), %ymm8
	vmovupd	32(%r13,%rbp,8), %ymm9
	vfmadd231pd	%ymm4, %ymm8, %ymm1
	vfmadd231pd	%ymm5, %ymm9, %ymm3

	add	$8, %rbp
	cmp	%rax, %rbp
	jb	.Lloop8

.Ltail4_setup:
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	# tail: 4 elements at a time
	mov	%r10, %rax
	and	$-4, %rax
	cmp	%rax, %rbp
	jae	.Ltail1_setup

.Lloop4:
	vmovupd	(%r8,%rbp,8), %ymm4
	vmovupd	(%r12,%rbp,8), %ymm6
	vmovupd	(%r13,%rbp,8), %ymm8
	vfmadd231pd	%ymm4, %ymm6, %ymm0
	vfmadd231pd	%ymm4, %ymm8, %ymm1
	add	$4, %rbp
	cmp	%rax, %rbp
	jb	.Lloop4

.Ltail1_setup:
	# horizontal reduce ymm0 -> xmm10 (sumA), ymm1 -> xmm11 (sumB)
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm10
	vunpckhpd	%xmm10, %xmm10, %xmm4
	vaddsd	%xmm4, %xmm10, %xmm10

	vextractf128	$1, %ymm1, %xmm5
	vaddpd	%xmm5, %xmm1, %xmm11
	vunpckhpd	%xmm11, %xmm11, %xmm5
	vaddsd	%xmm5, %xmm11, %xmm11

	cmp	%r10, %rbp
	jae	.Lrow_done

.Lloop1:
	vmovsd	(%r8,%rbp,8), %xmm4
	vmovsd	(%r12,%rbp,8), %xmm6
	vmovsd	(%r13,%rbp,8), %xmm8
	vfmadd231sd	%xmm4, %xmm6, %xmm10
	vfmadd231sd	%xmm4, %xmm8, %xmm11
	add	$1, %rbp
	cmp	%r10, %rbp
	jb	.Lloop1

.Lrow_done:
	vmulsd	%xmm12, %xmm10, %xmm10		# alpha * sumA
	vfmadd231sd	%xmm13, %xmm11, %xmm10	# + beta * sumB
	vmovsd	%xmm10, (%r9,%rbx,8)

	add	%r11, %r12
	add	%r11, %r13
	add	$1, %rbx
	cmp	%r10, %rbx
	jb	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
