# jacobi2d - 2D Jacobi stencil, 5-point, AVX ( doubles / 4 doubles per vector op)
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: tsteps=rdi, n=rsi, A=rdx, B=rcx
# GNU assembler, AT&T syntax.

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r13		# r13 = tsteps
	mov	%rsi, %r14		# r14 = n
	mov	%rdx, %r15		# r15 = src for pass 1 (A)
	mov	%rcx, %r12		# r12 = dst for pass 1 (B)
	mov	%rsi, %rbp		# rbp = row stride in bytes = 8*n
	shl	$3, %rbp

	vbroadcastsd	.Lc02(%rip), %ymm4   # ymm4 = 0.2 (all lanes), low lane for scalar vmulsd

	test	%r13, %r13
	jz	.Ldone

.Lts:					# ---- start of one timestep ----
	mov	$2, %rdi		# two passes per timestep

.Lpass:
	# row-base pointers for i = 1:
	#   r8 = src row i-1 (up), r9 = src row i (mid), r10 = src row i+1 (down)
	#   r11 = dst row i
	mov	%r15, %r8
	lea	(%r15,%rbp), %r9
	lea	(%r15,%rbp,2), %r10
	lea	(%r12,%rbp), %r11

	mov	%r14, %rbx		# row loop counter = n-2 (check before enter)
	sub	$2, %rbx
	jle	.Lpswap

.Lrow:
	# interior width m = n-2
	mov	%r14, %rcx
	sub	$2, %rcx
	mov	%rcx, %rsi
	and	$3, %rsi		# rsi = scalar tail count = m & 3
	shr	$2, %rcx		# rcx = vector iterations = m >> 2
	mov	$8, %rdx		# byte offset of j = 1 within the row

	test	%rcx, %rcx
	jz	.Ltail
.Lv:
	vmovupd	-8(%r9,%rdx), %ymm0	# mid[j-1 .. j+2]
	vmovupd	(%r10,%rdx), %ymm1	# down[j .. j+3]
	vmovupd	(%r8,%rdx), %ymm2	# up[j .. j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	8(%r9,%rdx), %ymm1	# mid[j+1 .. j+4]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r9,%rdx), %ymm1	# mid[j .. j+3] (center)
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rdx)
	add	$32, %rdx
	dec	%rcx
	jnz	.Lv

.Ltail:
	test	%rsi, %rsi
	jz	.Ladv
.Ls:
	vmovsd	(%r9,%rdx), %xmm0	# center
	vaddsd	(%r10,%rdx), %xmm0, %xmm0   # + down
	vaddsd	(%r8,%rdx), %xmm0, %xmm0    # + up
	vaddsd	-8(%r9,%rdx), %xmm0, %xmm0  # + left
	vaddsd	8(%r9,%rdx), %xmm0, %xmm0   # + right
	vmulsd	%xmm4, %xmm0, %xmm0	# * 0.2
	vmovsd	%xmm0, (%r11,%rdx)
	add	$8, %rdx
	dec	%rsi
	jnz	.Ls

.Ladv:
	add	%rbp, %r8
	add	%rbp, %r9
	add	%rbp, %r10
	add	%rbp, %r11
	dec	%rbx
	jnz	.Lrow

.Lpswap:
	# swap src and dst for the second pass (and back at end of pass 2)
	mov	%r15, %rax
	mov	%r12, %r15
	mov	%rax, %r12
	dec	%rdi
	jnz	.Lpass

	dec	%r13
	jnz	.Lts

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section	.rodata
	.align	8
.Lc02:
	.double	0.2
