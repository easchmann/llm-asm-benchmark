# jacobi2d - Jacobi 2D 5-point stencil, two updates per time step.
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, x86-64 System V, AVX2 (no AVX-512, no calls).

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %rbx		# rbx = n
	mov	%rdx, %r12		# r12 = source matrix base (A)
	mov	%rcx, %r13		# r13 = destination matrix base (B)
	lea	-2(%rbx), %r14		# r14 = m = n - 2 (interior rows/cols)
	mov	%rbx, %rbp
	shl	$3, %rbp		# rbp = row stride in bytes = n*8
	mov	%rbp, %r9
	neg	%r9			# r9 = -rbp (for the row-above load)

	# ymm15 = 0.2 broadcast in all four lanes
	vmovupd	.Lc02(%rip), %ymm15

	mov	%rdi, %r15		# r15 = tsteps countdown

.Ltime:
	mov	$2, %r8d		# two phases per time step

.Lphase:
	# Per phase: run stencil kernel with source = [r12], dest = [r13].
	# The source matrix is read; the destination matrix is written.
	mov	%r14, %rcx		# rcx = row counter (i = 1..n-2)

	# row starts for i = 1
	lea	(%r12,%rbp), %r10	# r10 = source row start
	lea	(%r13,%rbp), %r11	# r11 = destination row start

.Lrow:
	# Per-row loop counts: q = m >> 2 vector blocks, rem = m & 3 tail elem.
	mov	%r14, %rax
	shr	$2, %rax		# rax = q
	mov	%r14, %rdx
	and	$3, %rdx		# rdx = rem (0..3)
	lea	8(%r10), %rsi		# rsi = &src[i][1] (center of stencil)
	lea	8(%r11), %rdi		# rdi = &dst[i][1]

	test	%rax, %rax
	jz	.Ltail

	# ---- vector loop: 4 doubles per iteration ----
.Lvec:
	vmovupd	(%rsi), %ymm1		# center
	vmovupd	-8(%rsi), %ymm2		# left
	vmovupd	8(%rsi), %ymm3		# right
	vmovupd	(%rsi,%rbp), %ymm4	# row i+1
	vmovupd	(%rsi,%r9), %ymm5	# row i-1  (rsi - rbp)
	vaddpd	%ymm2, %ymm1, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	add	$32, %rsi
	add	$32, %rdi
	dec	%rax
	jnz	.Lvec

.Ltail:
	test	%rdx, %rdx
	jz	.Lnextrow

	# ---- scalar tail: 1..3 doubles, VEX-encoded scalar ops ----
.Lsc:
	vmovsd	(%rsi), %xmm1		# center
	vmovsd	-8(%rsi), %xmm2		# left
	vmovsd	8(%rsi), %xmm3		# right
	vmovsd	(%rsi,%rbp), %xmm4	# row i+1
	vmovsd	(%rsi,%r9), %xmm5	# row i-1
	vaddsd	%xmm2, %xmm1, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%rdx
	jnz	.Lsc

.Lnextrow:
	add	%rbp, %r10
	add	%rbp, %r11
	dec	%rcx
	jnz	.Lrow

	# swap source/destination for the second phase
	xchg	%r12, %r13
	dec	%r8
	jnz	.Lphase

	dec	%r15
	jnz	.Ltime

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align 32
.Lc02:
	.double	0.2
	.double	0.2
	.double	0.2
	.double	0.2
