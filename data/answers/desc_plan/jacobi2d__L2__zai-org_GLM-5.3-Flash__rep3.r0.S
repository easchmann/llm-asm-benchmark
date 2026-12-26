# jacobi2d -- double-buffered 5-point Jacobi stencil, 2 sweeps per timestep.
# void jacobi2d(long tsteps, long n, double *A, double *B)
# AT&T syntax, System V AMD64, GNU assembler. AVX (no AVX-512).

	.section .rodata
	.align 8
.LCstw:
	.double 0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# -------------------------------
# SWEEP srcrow, dstrow
#   \srcrow : pointer to element (i,1) of the source array's current row
#   \dstrow : pointer to element (i,1) of the destination array's current row
# Computes, for every interior i (1..n-2):
#   dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1] + src[i-1][j] + src[i+1][j])
#               for 1 <= j <= n-2
# Clobbers: rax, rcx, r8, r9, r10, ymm1-ymm5. Uses r12/r13 as given, bumps by r15.
# -------------------------------
.macro SWEEP srcrow, dstrow
	lea	-2(%rsi), %rbp		# (n-2) interior rows
.Lrowloop\@:
	mov	\srcrow, %r8		# srcC  -> element (i,j)
	mov	%r8, %rax
	sub	%r15, %rax		# srcUp -> element (i-1,j)
	mov	%r8, %r9
	add	%r15, %r9		# srcDn -> element (i+1,j)
	mov	\dstrow, %r10		# dstC  -> element (i,j)

	# ---- vector loop: 4 columns per iteration ----
	mov	(%rsp), %rcx		# v = (n-2) >> 2
	test	%rcx, %rcx
	jz	.Laftervec\@
.Lvecloop\@:
	vmovupd	(%r8), %ymm1		# center
	vmovupd	-8(%r8), %ymm2		# left
	vmovupd	8(%r8), %ymm3		# right
	vmovupd	(%rax), %ymm4		# up
	vmovupd	(%r9), %ymm5		# down
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	add	$32, %rax
	add	$32, %r8
	add	$32, %r9
	add	$32, %r10
	dec	%rcx
	jnz	.Lvecloop\@
.Laftervec\@:

	# ---- scalar tail: t = (n-2) & 3 columns ----
	mov	%rbx, %rcx		# t (0..3), constant for the whole call
	jrcxz	.LnoValidTail\@		# skip when t == 0
.Ltailloop\@:
	vmovsd	(%r8), %xmm1		# center
	vmovsd	-8(%r8), %xmm2		# left
	vmovsd	8(%r8), %xmm3		# right
	vmovsd	(%rax), %xmm4		# up
	vmovsd	(%r9), %xmm5		# down
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)
	add	$8, %rax
	add	$8, %r8
	add	$8, %r9
	add	$8, %r10
	dec	%rcx
	jnz	.Ltailloop\@
.LnoValidTail\@:

	# ---- advance to next interior row ----
	add	%r15, \srcrow
	add	%r15, \dstrow
	dec	%rbp
	jnz	.Lrowloop\@
.endm

jacobi2d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp		# keeps rsp 16-byte aligned (56 + 24 = 80)

	# Stack slots:
	#   0(%rsp)  : v = (n-2) >> 2  (vector iterations per row)
	#   8(%rsp)  : base of A
	#  16(%rsp)  : base of B
	mov	%rdx, 8(%rsp)
	mov	%rcx, 16(%rsp)
	mov	%rdi, %r14		# remaining timesteps

	lea	-2(%rsi), %rax		# w = n-2 (interior width)
	mov	%rax, %rbx
	and	$3, %rbx		# t = w & 3 (scalar tail count)
	shr	$2, %rax		# v = w >> 2
	mov	%rax, (%rsp)

	mov	%rsi, %r15
	shl	$3, %r15		# rowbytes = n * 8

	vbroadcastsd .LCstw(%rip), %ymm0	# 0.2 in all lanes (low lane for scalar tail)

.Ltimestep:
	# Sweep 1: A -> B
	mov	8(%rsp), %r12
	add	%r15, %r12
	add	$8, %r12		# &A[1][1]
	mov	16(%rsp), %r13
	add	%r15, %r13
	add	$8, %r13		# &B[1][1]
	SWEEP	%r12, %r13

	# Sweep 2: B -> A
	mov	16(%rsp), %r12
	add	%r15, %r12
	add	$8, %r12		# &B[1][1]
	mov	8(%rsp), %r13
	add	%r15, %r13
	add	$8, %r13		# &A[1][1]
	SWEEP	%r12, %r13

	dec	%r14
	jnz	.Ltimestep

	vzeroupper
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
