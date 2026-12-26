	.section .rodata
	.p2align 3
.Lheat3d_eighth:
	.double	0.125
.Lheat3d_quarter:
	.double	0.25

	.text

/*
 * Update one complete interior field:
 *   dst = 0.25*src + 0.125*(six nearest neighbors)
 *
 * Register use by this macro:
 *   r10 = positive plane stride in bytes
 *   rdi = negative plane stride in bytes
 *   r11 = positive row stride in bytes
 *   r9  = negative row stride in bytes
 *   r12 = current source i-plane
 *   r13 = current destination i-plane
 *   rbx = current source row's first interior element
 *   rbp = current destination row's first interior element
 *   r14 = i
 *   r15 = j
 *   rax = scratch/count
 *   rsi = n
 *   ymm6/xmm6 = broadcast 0.125
 *   ymm7/xmm7 = broadcast 0.25
 */
.macro HEAT3D_UPDATE SRC, DST
	movq	\SRC, %r12
	addq	%r10, %r12
	movq	\DST, %r13
	addq	%r10, %r13

	movq	$1, %r14
.Li_loop\@:
	leaq	8(%r12,%r11,1), %rbx
	leaq	8(%r13,%r11,1), %rbp
	movq	$1, %r15

.Lj_loop\@:
	/* Number of four-double vectors in this interior row. */
	movq	%rsi, %rax
	subq	$2, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jz	.Ltail\@

.Lvector_loop\@:
	/* k-1 and k+1 */
	vmovupd	-8(%rbx), %ymm1
	vmovupd	8(%rbx), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	/* j-1 and j+1 */
	vmovupd	(%rbx,%r9,1), %ymm2
	vmovupd	(%rbx,%r11,1), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	/* i-1 and i+1 */
	vmovupd	(%rbx,%rdi,1), %ymm4
	vmovupd	(%rbx,%r10,1), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	(%rbx), %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmulpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp)

	addq	$32, %rbx
	addq	$32, %rbp
	decq	%rax
	jnz	.Lvector_loop\@

.Ltail\@:
	/* Remaining 0..3 interior columns. */
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$3, %rax
	jz	.Lrow_done\@

.Lscalar_loop\@:
	vmovsd	-8(%rbx), %xmm1
	vmovsd	8(%rbx), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	(%rbx,%r9,1), %xmm2
	vmovsd	(%rbx,%r11,1), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	(%rbx,%rdi,1), %xmm4
	vmovsd	(%rbx,%r10,1), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	vmovsd	(%rbx), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbp)

	addq	$8, %rbx
	addq	$8, %rbp
	decq	%rax
	jnz	.Lscalar_loop\@

.Lrow_done\@:
	/* Advance from k = n-1 in this row to k = 1 in the next row. */
	addq	$16, %rbx
	addq	$16, %rbp

	incq	%r15
	movq	%rsi, %rax
	decq	%rax
	cmpq	%rax, %r15
	jb	.Lj_loop\@

	addq	%r10, %r12
	addq	%r10, %r13
	incq	%r14
	movq	%rsi, %rax
	decq	%rax
	cmpq	%rax, %r14
	jb	.Li_loop\@
.endm

	.p2align	4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* r8 = time-step count */
	movq	%rdi, %r8

	/* r10 = plane stride, rdi = -plane stride */
	movq	%rsi, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r10
	movq	%rax, %rdi
	negq	%rdi

	/* r11 = row stride, r9 = -row stride */
	movq	%rsi, %r11
	shlq	$3, %r11
	movq	%r11, %r9
	negq	%r9

	vbroadcastsd	.Lheat3d_eighth(%rip), %ymm6
	vbroadcastsd	.Lheat3d_quarter(%rip), %ymm7

	testq	%r8, %r8
	jle	.Ldone

.Ltime_loop:
	/* A -> B */
	HEAT3D_UPDATE %rdx, %rcx

	/* B -> A */
	HEAT3D_UPDATE %rcx, %rdx

	subq	$1, %r8
	jnz	.Ltime_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	heat3d, .-heat3d
	.section	.note.GNU-stack,"",@progbits
