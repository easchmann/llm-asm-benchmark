	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use inside:
#   r10 = n*8            (row stride in bytes)
#   r11 = n-2            (last interior index)
#   rbx = n-5            (largest j with j+3 <= n-2, for the AVX loop)
#   rbp = 2*tsteps       (remaining sweeps; A->B and B->A alternate)
#   r8  = src base, r9 = dst base   (swapped after every sweep)
#   r12 = i (row), r13 = src row ptr, r14 = dst row ptr
#   rax = src row i+1 ptr, rcx = src row i-1 ptr
#   r15 = j (column)
#   ymm5/xmm5 = 0.2 broadcast
	.p2align	4
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r10
	shlq	$3, %r10		# r10 = n*8
	leaq	-2(%rsi), %r11		# r11 = n-2
	leaq	-5(%rsi), %rbx		# rbx = n-5
	movq	%rdx, %r8		# src = A
	movq	%rcx, %r9		# dst = B
	leaq	(%rdi,%rdi), %rbp	# total sweeps = 2*tsteps
	vbroadcastsd	.LC0(%rip), %ymm5

# ---------------- one full sweep: dst = stencil(src) ---------------
	.p2align	4
.Lsweep:
	movq	$1, %r12		# i = 1
	leaq	(%r8,%r10), %r13	# src row 1
	leaq	(%r9,%r10), %r14	# dst row 1

.Lrow:
	cmpq	%r11, %r12
	jg	.Lsweep_done		# while i <= n-2

	movq	%r13, %rax
	addq	%r10, %rax		# rax = src row i+1 ("down")
	movq	%r13, %rcx
	subq	%r10, %rcx		# rcx = src row i-1 ("up")

	movq	$1, %r15		# j = 1

# vectorized interior loop: 4 doubles per iteration
.Lvec:
	cmpq	%rbx, %r15
	jg	.Lvec_done		# while j+3 <= n-2

	vmovupd	(%r13,%r15,8), %ymm0	# center  src[i][j..j+3]
	vmovupd	-8(%r13,%r15,8), %ymm1	# left    src[i][j-1..]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r13,%r15,8), %ymm1	# right   src[i][j+1..]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rax,%r15,8), %ymm1	# down    src[i+1][j..]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rcx,%r15,8), %ymm1	# up      src[i-1][j..]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0	# * 0.2
	vmovupd	%ymm0, (%r14,%r15,8)	# dst[i][j..j+3]

	addq	$4, %r15
	jmp	.Lvec
.Lvec_done:

# scalar cleanup for remaining columns (j <= n-2)
.Lscalar:
	cmpq	%r11, %r15
	jg	.Lscalar_done

	vmovsd	(%r13,%r15,8), %xmm0	# center
	vmovsd	-8(%r13,%r15,8), %xmm1	# left
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r13,%r15,8), %xmm1	# right
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rax,%r15,8), %xmm1	# down
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rcx,%r15,8), %xmm1	# up
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0	# * 0.2
	vmovsd	%xmm0, (%r14,%r15,8)

	incq	%r15
	jmp	.Lscalar
.Lscalar_done:

	addq	%r10, %r13		# next row
	addq	%r10, %r14
	incq	%r12
	jmp	.Lrow

.Lsweep_done:
	xchgq	%r8, %r9		# swap src/dst: A->B, then B->A, ...
	decq	%rbp
	jnz	.Lsweep

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LC0:
	.double	0.2
