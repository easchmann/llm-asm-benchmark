	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Vector constants: 0.125 and 0.25
	vbroadcastsd	.LC_one_eighth(%rip), %ymm15
	vbroadcastsd	.LC_one_quarter(%rip), %ymm14

	# Precompute strides and bounds from n:
	#   rbp = n - 2        (interior index bound, i/j/k <= rbp)
	#   r14 = 8*n          (byte stride of the j index)
	#   r15 = 8*n*n        (byte stride of the i index)
	#   rsi = n - 5        (largest k for which a 4-wide vector fits)
	leaq	-2(%rsi), %rbp
	leaq	0(,%rsi,8), %r14
	movq	%rsi, %rax
	imulq	%rax, %rax
	leaq	0(,%rax,8), %r15
	leaq	-5(%rsi), %rsi

	# 2*tsteps half-steps: B<-A and A<-B alternate
	addq	%rdi, %rdi
	movq	%rdx, %r12		# r12 = src (starts as A)
	movq	%rcx, %r13		# r13 = dst (starts as B)

.Lphase_loop:
	# rbx = &src[1][1][0]; invariant: at top of each i/j iteration
	# rbx points at src[i][j][0]
	leaq	(%r12,%r15), %rbx
	addq	%r14, %rbx
	movq	$1, %r8			# i = 1

.Li_loop:
	movq	$1, %r9			# j = 1

.Lj_loop:
	movq	$1, %r10		# k = 1
	cmpq	%rsi, %r10
	jg	.Lscalar_entry

	# Vectorized k loop: dst[i][j][k..k+3] =
	#   0.25*c + 0.125*(left+right+down+up+back+front)
.Lk_vec:
	vmovupd	(%rbx,%r10,8), %ymm0	# center
	vmovupd	-8(%rbx,%r10,8), %ymm1	# k-1
	vmovupd	8(%rbx,%r10,8), %ymm2	# k+1
	leaq	(%rbx,%r10,8), %rax	# rax = &src[i][j][k]
	movq	%rax, %r11
	subq	%r14, %r11
	vmovupd	(%r11), %ymm3		# j-1
	vmovupd	(%rax,%r14), %ymm4	# j+1
	movq	%rax, %r11
	subq	%r15, %r11
	vmovupd	(%r11), %ymm5		# i-1
	vmovupd	(%rax,%r15), %ymm6	# i+1

	vaddpd	%ymm2, %ymm1, %ymm7
	vaddpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm5, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm7, %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7	# 0.125 * (neighbors sum)
	vmulpd	%ymm14, %ymm0, %ymm0	# 0.25 * center
	vaddpd	%ymm0, %ymm7, %ymm7

	subq	%r12, %rax		# dst = src_base_delta + dst_base
	vmovupd	%ymm7, (%rax,%r13)

	addq	$4, %r10
	cmpq	%rsi, %r10
	jle	.Lk_vec

.Lscalar_entry:
	cmpq	%rbp, %r10
	jg	.Lrow_done

	# Scalar remainder loop for k up to n-2
.Lk_scalar:
	vmovsd	(%rbx,%r10,8), %xmm0	# center
	vmovsd	-8(%rbx,%r10,8), %xmm1	# k-1
	vmovsd	8(%rbx,%r10,8), %xmm2	# k+1
	leaq	(%rbx,%r10,8), %rax
	movq	%rax, %r11
	subq	%r14, %r11
	vmovsd	(%r11), %xmm3		# j-1
	vmovsd	(%rax,%r14), %xmm4	# j+1
	movq	%rax, %r11
	subq	%r15, %r11
	vmovsd	(%r11), %xmm5		# i-1
	vmovsd	(%rax,%r15), %xmm6	# i+1

	vaddsd	%xmm2, %xmm1, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmulsd	%xmm15, %xmm7, %xmm7
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

	subq	%r12, %rax
	vmovsd	%xmm7, (%rax,%r13)

	addq	$1, %r10
	cmpq	%rbp, %r10
	jle	.Lk_scalar

.Lrow_done:
	addq	%r14, %rbx		# advance to next j row
	addq	$1, %r9
	cmpq	%rbp, %r9
	jle	.Lj_loop

	# rbx is now &src[i][n-1][0]; move it to &src[i+1][1][0]:
	# add n*n*8 - (n-2)*n*8
	movq	%rbp, %rax
	imulq	%r14, %rax
	addq	%r15, %rbx
	subq	%rax, %rbx
	addq	$1, %r8
	cmpq	%rbp, %r8
	jle	.Li_loop

	xchgq	%r12, %r13		# swap src and dst
	subq	$1, %rdi
	jne	.Lphase_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC_one_eighth:
	.double	0.125
.LC_one_quarter:
	.double	0.25

	.section	.note.GNU-stack,"",@progbits
