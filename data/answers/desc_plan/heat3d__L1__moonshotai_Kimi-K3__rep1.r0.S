# heat3d - 3D 7-point heat stencil
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Element (i,j,k) at byte offset 8*((i*n + j)*n + k).
# System V AMD64, GNU as, AT&T syntax. AVX only (no AVX-512, no FMA).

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

	# ---- setup ----
	movq	%rdx, %r12		# r12 = src (A on first sweep)
	movq	%rcx, %r13		# r13 = dst (B on first sweep)
	leaq	(%rsi,%rsi), %r10
	leaq	(%r8,%r8), %r8		# (dummy-safe two-step, rewritten below)
	movq	%rsi, %r8
	shlq	$3, %r8			# r8  = 8*n      (j-stride in bytes)
	movq	%rsi, %rax
	imulq	%rsi, %rax		# rax = n*n
	shlq	$3, %rax
	movq	%rax, %r9		# r9  = 8*n*n    (i-stride in bytes)
	leaq	-2(%rsi), %r10		# r10 = m = n-2  (interior extent)
	movq	%r10, %r11
	shrq	$2, %r11		# r11 = m/4      (vector iterations/row)
	addq	%rdi, %rdi		# rdi = 2*tsteps (sweep counter)
	vbroadcastsd	.LC0(%rip), %ymm15	# ymm15 = 0.125 in all lanes

	# ---- sweep loop: 2*tsteps iterations, alternating src/dst ----
.Lsweep:
	movl	$1, %ebx		# i = 1
.Li_loop:
	movl	$1, %ebp		# j = 1
.Lj_loop:
	# byte offset of (i,j,0): rax = (i*n + j) * 8*n
	movq	%rbx, %rax
	imulq	%rsi, %rax		# rax = i*n
	addq	%rbp, %rax		# rax = i*n + j
	imulq	%r8, %rax		# rax = (i*n + j)*8*n
	leaq	8(%r12,%rax), %r15	# p = &src[i][j][1]
	leaq	8(%r13,%rax), %r14	# q = &dst[i][j][1]

	# ---- vector k loop: m/4 iterations of 4 doubles ----
	movq	%r11, %rcx
	testq	%rcx, %rcx
	jz	.Ltail_setup
.Lkvec:
	vmovupd	(%r15), %ymm0			# c
	vaddpd	%ymm0, %ymm0, %ymm1		# 2*c

	leaq	(%r15,%r9), %rax		# i+1
	movq	%r15, %rdx
	subq	%r9, %rdx			# i-1
	vmovupd	(%rax), %ymm2
	vmovupd	(%rdx), %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2		# A[i+1] - 2c
	vaddpd	%ymm3, %ymm2, %ymm2		# + A[i-1]
	vmulpd	%ymm15, %ymm2, %ymm2		# * 0.125
	vaddpd	%ymm2, %ymm0, %ymm0		# accumulate

	leaq	(%r15,%r8), %rax		# j+1
	movq	%r15, %rdx
	subq	%r8, %rdx			# j-1
	vmovupd	(%rax), %ymm2
	vmovupd	(%rdx), %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	8(%r15), %ymm2			# k+1
	vmovupd	-8(%r15), %ymm3			# k-1
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	%ymm0, (%r14)			# store dst
	addq	$32, %r15
	addq	$32, %r14
	decq	%rcx
	jnz	.Lkvec

	# ---- scalar tail: m & 3 elements ----
.Ltail_setup:
	movq	%r10, %rcx
	andl	$3, %ecx
	jz	.Lrow_done
.Lktail:
	vmovsd	(%r15), %xmm0			# c
	vaddsd	%xmm0, %xmm0, %xmm1		# 2*c

	leaq	(%r15,%r9), %rax		# i+1
	movq	%r15, %rdx
	subq	%r9, %rdx			# i-1
	vmovsd	(%rax), %xmm2
	vmovsd	(%rdx), %xmm3
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	leaq	(%r15,%r8), %rax		# j+1
	movq	%r15, %rdx
	subq	%r8, %rdx			# j-1
	vmovsd	(%rax), %xmm2
	vmovsd	(%rdx), %xmm3
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmovsd	8(%r15), %xmm2			# k+1
	vmovsd	-8(%r15), %xmm3			# k-1
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmovsd	%xmm0, (%r14)			# store dst
	addq	$8, %r15
	addq	$8, %r14
	decq	%rcx
	jnz	.Lktail

.Lrow_done:
	incq	%rbp
	cmpq	%r10, %rbp		# j <= m ?
	jle	.Lj_loop
	incq	%rbx
	cmpq	%r10, %rbx		# i <= m ?
	jle	.Li_loop

	xchgq	%r12, %r13		# swap src/dst roles
	decq	%rdi
	jnz	.Lsweep

	# ---- epilogue ----
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	heat3d, .-heat3d

	.section .rodata
	.align 8
.LC0:
	.quad	0x3FC0000000000000	# 0.125
