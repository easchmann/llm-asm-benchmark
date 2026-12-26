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
	subq	$8, %rsp		# [rsp] = half-step counter (2*tsteps)

	/*
	 * Register map
	 *   rdi  n-1              (end of the scalar k loop)
	 *   rsi  source base      (swapped with rcx after every half-step)
	 *   rcx  destination base
	 *   rdx  8*n   (stride between two (i,j) lines)
	 *   r15  8*n*n (stride between two i planes)
	 *   r11  1 + ((n-2) & -4) (end of the vector part over k)
	 *   r8   i-loop counter (n-2)
	 *   r9   j-loop counter (n-2)
	 *   r10  k index
	 *   rax  source line (i,j,0)
	 *   rbx  source line (i-1,j,0)
	 *   rbp  source line (i+1,j,0)
	 *   r12  source line (i,j-1,0)
	 *   r13  source line (i,j+1,0)
	 *   r14  destination line (i,j,0)
	 *   ymm15  0.125 in all lanes
	 */

	leaq	(%rdi,%rdi), %r15	# r15 = 2 * tsteps
	movq	%r15, (%rsp)

	movq	%rsi, %rax		# rax = n
	movq	%rdx, %rsi		# rsi = A (current source array)

	leaq	(,%rax,8), %rdx		# rdx = 8*n
	movq	%rax, %r15
	imulq	%rax, %r15		# r15 = n*n
	leaq	(,%r15,8), %r15		# r15 = 8*n*n
	leaq	-1(%rax), %rdi		# rdi = n-1
	leaq	-2(%rax), %r11		# r11 = n-2
	andq	$-4, %r11
	incq	%r11			# r11 = 1 + ((n-2) & -4)

	vmovupd	.Lconst0125(%rip), %ymm15

.Lhalf:
	leaq	(%rsi,%r15,1), %rax	# source line (1,0,0)
	leaq	(%rcx,%r15,1), %r14	# destination line (1,0,0)
	leaq	-1(%rdi), %r8		# i loop: n-2 iterations

.Liloop:
	leaq	-1(%rdi), %r9		# j loop: n-2 iterations

.Ljloop:
	addq	%rdx, %rax		# source line (i,j,0)
	addq	%rdx, %r14		# destination line (i,j,0)
	leaq	(%rax,%r15,1), %rbp	# (i+1,j,0)
	leaq	(%rax,%rdx,1), %r13	# (i,j+1,0)
	movq	%rax, %rbx
	subq	%r15, %rbx		# (i-1,j,0)
	movq	%rax, %r12
	subq	%rdx, %r12		# (i,j-1,0)

	movl	$1, %r10d		# k = 1
	cmpq	%r11, %r10
	jae	.Lscalar

	/* vector part over k: 4 elements per iteration */
.Lvector:
	vmovupd	(%rax,%r10,8), %ymm0	# c
	vmovupd	(%rbx,%r10,8), %ymm1	# (i-1,j,k)
	vmovupd	(%rbp,%r10,8), %ymm2	# (i+1,j,k)
	vaddpd	%ymm0, %ymm0, %ymm3	# 2*c
	vsubpd	%ymm3, %ymm2, %ymm4	# (i+1) - 2c
	vaddpd	%ymm1, %ymm4, %ymm4	# + (i-1)          = d_i
	vmovupd	(%r12,%r10,8), %ymm1	# (i,j-1,k)
	vmovupd	(%r13,%r10,8), %ymm2	# (i,j+1,k)
	vsubpd	%ymm3, %ymm2, %ymm5	# (j+1) - 2c
	vaddpd	%ymm1, %ymm5, %ymm5	# + (j-1)          = d_j
	vmovupd	-8(%rax,%r10,8), %ymm1	# (i,j,k-1 .. k+2)
	vmovupd	 8(%rax,%r10,8), %ymm2	# (i,j,k+1 .. k+4)
	vsubpd	%ymm3, %ymm2, %ymm6	# (k+1) - 2c
	vaddpd	%ymm1, %ymm6, %ymm6	# + (k-1)          = d_k
	vmulpd	%ymm15, %ymm4, %ymm4	# .125 * d_i
	vmulpd	%ymm15, %ymm5, %ymm5	# .125 * d_j
	vmulpd	%ymm15, %ymm6, %ymm6	# .125 * d_k
	vaddpd	%ymm4, %ymm0, %ymm4	# c + .125*d_i
	vaddpd	%ymm5, %ymm4, %ymm4	# + .125*d_j
	vaddpd	%ymm6, %ymm4, %ymm4	# + .125*d_k
	vmovupd	%ymm4, (%r14,%r10,8)
	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lvector

	/* scalar tail over k */
.Lscalar:
	cmpq	%rdi, %r10
	jae	.Lline

.Lsloop:
	vmovsd	(%rax,%r10,8), %xmm0	# c
	vmovsd	(%rbx,%r10,8), %xmm1	# (i-1,j,k)
	vmovsd	(%rbp,%r10,8), %xmm2	# (i+1,j,k)
	vaddsd	%xmm0, %xmm0, %xmm3	# 2*c
	vsubsd	%xmm3, %xmm2, %xmm4	# (i+1) - 2c
	vaddsd	%xmm1, %xmm4, %xmm4	# + (i-1)          = d_i
	vmovsd	(%r12,%r10,8), %xmm1	# (i,j-1,k)
	vmovsd	(%r13,%r10,8), %xmm2	# (i,j+1,k)
	vsubsd	%xmm3, %xmm2, %xmm5	# (j+1) - 2c
	vaddsd	%xmm1, %xmm5, %xmm5	# + (j-1)          = d_j
	vmovsd	-8(%rax,%r10,8), %xmm1	# (i,j,k-1)
	vmovsd	 8(%rax,%r10,8), %xmm2	# (i,j,k+1)
	vsubsd	%xmm3, %xmm2, %xmm6	# (k+1) - 2c
	vaddsd	%xmm1, %xmm6, %xmm6	# + (k-1)          = d_k
	vmulsd	%xmm15, %xmm4, %xmm4	# .125 * d_i
	vmulsd	%xmm15, %xmm5, %xmm5	# .125 * d_j
	vmulsd	%xmm15, %xmm6, %xmm6	# .125 * d_k
	vaddsd	%xmm4, %xmm0, %xmm4	# c + .125*d_i
	vaddsd	%xmm5, %xmm4, %xmm4	# + .125*d_j
	vaddsd	%xmm6, %xmm4, %xmm4	# + .125*d_k
	vmovsd	%xmm4, (%r14,%r10,8)
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lsloop

.Lline:
	decq	%r9
	jnz	.Ljloop

	/*
	 * rax currently points at line (i, n-2, 0);
	 * line (i+1,0,0) = line (i,n-2,0) + 8n*n - (n-2)*8n = rax + 16n
	 */
	leaq	(%rax,%rdx,2), %rax
	leaq	(%r14,%rdx,2), %r14
	decq	%r8
	jnz	.Liloop

	xchgq	%rsi, %rcx		# swap source and destination
	decq	(%rsp)
	jnz	.Lhalf

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	5
.Lconst0125:
	.double	0.125, 0.125, 0.125, 0.125
