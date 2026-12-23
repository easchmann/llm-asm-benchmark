	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# The seventh argument, r, is passed on the stack.
	movq	8(%rsp), %r10

	# Zero s[0..m-1].
	movq	%rcx, %rax
	movq	%rdi, %r11
	vxorpd	%ymm0, %ymm0, %ymm0

.Lzero_vector:
	cmpq	$4, %r11
	jb	.Lzero_scalar
	vmovdqu	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r11
	jmp	.Lzero_vector

.Lzero_scalar:
	testq	%r11, %r11
	je	.Lzero_done
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r11
	jmp	.Lzero_scalar

.Lzero_done:
	# rdi = size of one matrix row in bytes.
	# r11 = byte offset at which the scalar tail begins.
	movq	%rdi, %r11
	shlq	$3, %r11
	movq	%r11, %rdi
	andq	$-32, %r11

	# Each iteration processes one row of A.  The dot product and the
	# update of s are fused so that each A element is loaded only once.
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0       # vector dot-product accumulator
	vbroadcastsd	(%r10), %ymm4       # r[i]
	xorl	%eax, %eax                # byte offset within the row

.Lvector_loop:
	cmpq	%r11, %rax
	jae	.Lreduce_dot

	vmovupd	(%rdx,%rax), %ymm1        # four A elements
	vmulpd	(%r9,%rax), %ymm1, %ymm2  # A[i,j] * p[j]
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm4, %ymm1, %ymm2       # r[i] * A[i,j]
	vaddpd	(%rcx,%rax), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax)

	addq	$32, %rax
	jmp	.Lvector_loop

.Lreduce_dot:
	# Reduce the four vector lanes to one scalar in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	(%r9,%rax), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm4, %xmm1, %xmm2
	vaddsd	(%rcx,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax)

	addq	$8, %rax
	jmp	.Lscalar_loop

.Lrow_done:
	vmovsd	%xmm0, (%r8)              # q[i]
	addq	$8, %r8
	addq	$8, %r10
	addq	%rdi, %rdx                # next row of A
	decq	%rsi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
