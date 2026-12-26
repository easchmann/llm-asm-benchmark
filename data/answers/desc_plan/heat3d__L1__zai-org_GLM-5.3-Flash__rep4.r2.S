# heat3d - 3D heat stencil, 7-point, tsteps time steps.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Element (i,j,k) of array X is at X + 8*(i*n*n + j*n + k).
#
# One time step = two identical half-steps (A->B, then B->A) with the
# source/destination base pointers swapped, so we run 2*tsteps half-steps.
#
# The j-1 neighbor is at src - 8n and the i-1 neighbor at src - 8*n*n.
# Since x86 has no negative-index registers, r8 holds -8n (negated row
# stride) and rdx holds -8*n*n (negated plane stride) so those loads can
# be expressed as (rsi, r8) and (rsi, rdx).
#
# NOTE: rdx (A) must be saved into r12 BEFORE rdx is overwritten with
# the negated plane stride.

	.text
	.globl	heat3d
	.type	heat3d, @function

	.section .rodata
	.align	8
.Lc125:
	.double	0.125

	.text
heat3d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# save array pointers first (they live in rdx/rcx which get reused)
	mov	%rdx, %r12		# r12 = source array (A first)
	mov	%rcx, %r13		# r13 = destination array (B first)

	mov	%rsi, %r14		# r14 = n
	lea	(%rdi,%rdi), %r15	# r15 = 2*tsteps half-steps
	mov	%rsi, %rbx
	shl	$3, %rbx		# rbx = 8*n   (stride in j)
	mov	%rsi, %rbp
	imul	%rsi, %rbp
	shl	$3, %rbp		# rbp = 8*n*n (stride in i)
	mov	%rbx, %r8
	neg	%r8			# r8  = -8*n   (negated j stride)
	mov	%rbp, %rdx
	neg	%rdx			# rdx = -8*n*n (negated i stride)
	vbroadcastsd .Lc125(%rip), %ymm7	# ymm7 = 0.125

	test	%r15, %r15
	jz	.Ldone

.Lhalf:
	# running src/dst pointers at element (1,1,1): base + 8*(n*n + n + 1)
	lea	(%r12,%rbp), %rsi
	lea	8(%rsi,%rbx), %rsi
	lea	(%r13,%rbp), %rdi
	lea	8(%rdi,%rbx), %rdi
	lea	-2(%r14), %r10		# i loop counter = n-2

.Li_loop:
	lea	-2(%r14), %r9		# j loop counter = n-2

.Lj_loop:
	# k is split into 4-wide AVX chunks plus a scalar tail
	mov	%r14, %rax
	sub	$2, %rax
	shr	$2, %rax		# number of full 4-element chunks
	jz	.Ltail

.Lv_loop:
	vmovupd	(%rsi), %ymm0		# center c
	vmovupd	8(%rsi), %ymm1		# k+
	vsubpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1	# kp - 2c
	vaddpd	-8(%rsi), %ymm1, %ymm1	# + km   (k index: +/- 8 bytes)
	vmulpd	%ymm7, %ymm1, %ymm1	# 0.125 * (kp - 2c + km)
	vaddpd	%ymm0, %ymm1, %ymm1	# c + k-term
	vmovupd	(%rsi,%rbx), %ymm2	# j+   (row stride rbx)
	vsubpd	%ymm0, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%rsi,%r8), %ymm2, %ymm2	# + j-   (rsi - rbx)
	vmulpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1	# + j-term
	vmovupd	(%rsi,%rbp), %ymm2	# i+   (plane stride rbp)
	vsubpd	%ymm0, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%rsi,%rdx), %ymm2, %ymm2	# + i-   (rsi - rbp)
	vmulpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1	# + i-term
	vmovupd	%ymm1, (%rdi)
	add	$32, %rsi
	add	$32, %rdi
	dec	%rax
	jnz	.Lv_loop

.Ltail:
	mov	%r14, %rcx
	sub	$2, %rcx
	and	$3, %rcx		# tail count = (n-2) & 3
	jz	.Lj_advance

.Ls_loop:
	vmovsd	(%rsi), %xmm0		# center c
	vmovsd	8(%rsi), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vaddsd	-8(%rsi), %xmm1, %xmm1	# km
	vmulsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rsi,%rbx), %xmm2	# jp
	vsubsd	%xmm0, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rsi,%r8), %xmm2, %xmm2	# jm (rsi - rbx)
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rsi,%rbp), %xmm2	# ip
	vsubsd	%xmm0, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rsi,%rdx), %xmm2, %xmm2	# im (rsi - rbp)
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%rcx
	jnz	.Ls_loop

.Lj_advance:
	# after finishing k range, pointer sits at (i, j, n-1);
	# +2 elements lands on (i, j+1, 1)
	add	$16, %rsi
	add	$16, %rdi
	dec	%r9
	jnz	.Lj_loop

	# pointer sits at (i, n-1, 1); +2n elements lands on (i+1, 1, 1)
	lea	(%rsi,%rbx,2), %rsi
	lea	(%rdi,%rbx,2), %rdi
	dec	%r10
	jnz	.Li_loop

.Lswap:
	mov	%r12, %rax		# swap source and destination arrays
	mov	%r13, %r12
	mov	%rax, %r13
	dec	%r15
	jnz	.Lhalf

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	heat3d, .-heat3d
