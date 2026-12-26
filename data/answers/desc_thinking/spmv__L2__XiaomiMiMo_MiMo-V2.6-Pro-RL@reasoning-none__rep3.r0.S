	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$128, %rsp

	movq	%rdx, -8(%rbp)		# rowptr
	movq	%rcx, -16(%rbp)		# col
	movq	%r8, -24(%rbp)		# val
	movq	%r9, -32(%rbp)		# x
	movq	24(%rbp), %rax		# y (7th parameter)
	movq	%rax, -40(%rbp)

	movq	%rdi, -48(%rbp)		# nrows
	movq	%rsi, -56(%rbp)		# ncols

	movq	$0, -64(%rbp)		# i (row index)

.Lrows:
	movq	-64(%rbp), %rax
	cmpq	-48(%rbp), %rax
	jge	.Ldone

	movq	-8(%rbp), %rsi		# rowptr
	lea	(%rsi,%rax,8), %rsi
	movq	(%rsi), %r8		# start
	movq	8(%rsi), %r9		# end

	pxor	%xmm4, %xmm4		# acc.lo
	pxor	%xmm5, %xmm5		# acc.hi

	cmpq	%r8, %r9
	jle	.Lstore

	# Align m to multiple of 4*8 = 32 bytes.
	movq	%r8, %r10
	movq	$0xfffffffffffffff0, %rax
	andq	%r10, %rax
	addq	$32, %rax
	movq	%rax, -80(%rbp)		# aligned start

.Lprologue:
	cmpq	-80(%rbp), %r8
	jae	.Lbody

	movq	-16(%rbp), %rcx		# col
	movq	(%rcx,%r8,8), %rax	# col[m]

	movq	-32(%rbp), %rcx		# x
	movsd	(%rcx,%rax,8), %xmm0

	movq	-24(%rbp), %rcx		# val
	mulsd	(%rcx,%r8,8), %xmm0

	addsd	%xmm0, %xmm4

	addq	$1, %r8
	jmp	.Lprologue

.Lbody:
	movq	%r9, %r11
	subq	$4, %r11
	cmpq	%r8, %r11
	jl	.Lepilogue

	vzeroupper

.Lloop4:
	movq	-24(%rbp), %rcx		# val
	vmovupd	(%rcx,%r8,8), %ymm0
	vmovupd	32(%rcx,%r8,8), %ymm1

	movq	-16(%rbp), %rcx		# col
	movq	(%rcx,%r8,8), %rax
	movq	8(%rcx,%r8,8), %rdx
	movq	16(%rcx,%r8,8), %rsi
	movq	24(%rcx,%r8,8), %rdi

	movq	-32(%rbp), %rcx		# x
	vbroadcastsd	(%rcx,%rax,8), %ymm2
	vbroadcastsd	(%rcx,%rdx,8), %ymm3
	vbroadcastsd	(%rcx,%rsi,8), %ymm8
	vbroadcastsd	(%rcx,%rdi,8), %ymm9

	vperm2f128	$32, %ymm3, %ymm2, %ymm4
	vperm2f128	$32, %ymm9, %ymm8, %ymm5

	vunpcklpd	%ymm5, %ymm4, %ymm2
	vunpckhpd	%ymm5, %ymm4, %ymm3

	vunpcklpd	%ymm3, %ymm2, %ymm4
	vunpckhpd	%ymm3, %ymm2, %ymm5

	vmulpd	%ymm4, %ymm0, %ymm4
	vmulpd	%ymm5, %ymm1, %ymm5

	vaddpd	%ymm4, %ymm10, %ymm10
	vaddpd	%ymm5, %ymm11, %ymm11

	addq	$4, %r8
	cmpq	%r11, %r8
	jle	.Lloop4

.Lepilogue:
.Lepilogue_loop:
	cmpq	%r8, %r9
	jle	.Lreduce

	movq	-16(%rbp), %rcx		# col
	movq	(%rcx,%r8,8), %rax

	movq	-32(%rbp), %rcx		# x
	movsd	(%rcx,%rax,8), %xmm0

	movq	-24(%rbp), %rcx		# val
	mulsd	(%rcx,%r8,8), %xmm0

	addsd	%xmm0, %xmm4

	addq	$1, %r8
	jmp	.Lepilogue

.Lreduce:
	vzeroupper
	vaddpd	%ymm11, %ymm10, %ymm10
	vextractf128	$1, %ymm10, %xmm11
	vaddpd	%xmm11, %xmm10, %xmm10
	vaddpd	%xmm10, %xmm4, %xmm4
	haddpd	%xmm4, %xmm4

.Lstore:
	movq	-40(%rbp), %rcx		# y
	movq	-64(%rbp), %rax
	movsd	%xmm4, (%rcx,%rax,8)

	addq	$1, -64(%rbp)
	jmp	.Lrows

.Ldone:
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.section	.note.GNU-stack,"",@progbits
