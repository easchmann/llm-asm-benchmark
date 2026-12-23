	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Strategy: each timestep is two relaxation half-steps (A->B, then B->A).
# We run 2*tsteps half-steps, swapping the src/dst base pointers after
# each half-step.  The update for one point is evaluated in exactly the
# order of the C expression:
#   dst = ((c + 0.125*(ip - 2c + im)) + 0.125*(jp - 2c + jm))
#         + 0.125*(kp - 2c + km)
# The k (last) index is vectorized with 256-bit AVX.
#
# Register map:
#   r14 = current src base, r15 = current dst base (swapped per half-step)
#   rcx = dst - src byte delta   r12 = half-steps remaining
#   r8  = +8*n (j stride)        r9  = -8*n
#   r10 = +8*n*n (i stride)      r11 = -8*n*n
#   rbx = m = n-2 (interior extent)
#   r13 = &src[i][1][1]          rdi = i counter
#   rax = &src[i][j][1]          rsi = j counter
#   rdx = running &src[i][j][k]  rbp = k-loop counter
#   ymm12 = broadcast 0.125

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rax
	imulq	%rsi, %rax		# n*n
	movq	%rsi, %r8
	shlq	$3, %r8			# r8  = +8*n
	movq	%rax, %r10
	shlq	$3, %r10		# r10 = +8*n*n
	movq	%r8, %r9
	negq	%r9			# r9  = -8*n
	movq	%r10, %r11
	negq	%r11			# r11 = -8*n*n
	leaq	-2(%rsi), %rbx		# rbx = m = n-2
	movq	%rdx, %r14		# src = A
	movq	%rcx, %r15		# dst = B
	leaq	(%rdi,%rdi), %r12	# half-steps = 2*tsteps
	vbroadcastsd .LC0(%rip), %ymm12	# 0.125 in all lanes

.Lhalfstep:
	movq	%r15, %rcx
	subq	%r14, %rcx		# rcx = dst - src (byte delta)
	leaq	(%r14,%r10), %r13
	addq	%r8, %r13
	addq	$8, %r13		# r13 = &src[1][1][1]
	movq	%rbx, %rdi		# i = m

	.p2align 4
.Li_loop:
	movq	%r13, %rax		# rax = &src[i][1][1]
	movq	%rbx, %rsi		# j = m

	.p2align 4
.Lj_loop:
	movq	%rax, %rdx		# rdx = &src[i][j][1]
	movq	%rbx, %rbp
	shrq	$2, %rbp		# number of 4-wide vectors
	testq	%rbp, %rbp
	jz	.Ltail_setup

	.p2align 4
.Lk_vec:
	vmovupd	(%rdx), %ymm0		# c  = A[i][j][k]
	vmovupd	(%rdx,%r10), %ymm1	# ip = A[i+1][j][k]
	vmovupd	(%rdx,%r11), %ymm2	# im = A[i-1][j][k]
	vmovupd	(%rdx,%r8), %ymm3	# jp = A[i][j+1][k]
	vmovupd	(%rdx,%r9), %ymm4	# jm = A[i][j-1][k]
	vmovupd	8(%rdx), %ymm5		# kp = A[i][j][k+1]
	vmovupd	-8(%rdx), %ymm6		# km = A[i][j][k-1]
	vaddpd	%ymm0, %ymm0, %ymm7	# 2*c
	vsubpd	%ymm7, %ymm1, %ymm1	# ip - 2*c
	vsubpd	%ymm7, %ymm3, %ymm3	# jp - 2*c
	vsubpd	%ymm7, %ymm5, %ymm5	# kp - 2*c
	vaddpd	%ymm2, %ymm1, %ymm1	# + im
	vaddpd	%ymm4, %ymm3, %ymm3	# + jm
	vaddpd	%ymm6, %ymm5, %ymm5	# + km
	vmulpd	%ymm12, %ymm1, %ymm1	# * 0.125
	vmulpd	%ymm12, %ymm3, %ymm3
	vmulpd	%ymm12, %ymm5, %ymm5
	vaddpd	%ymm1, %ymm0, %ymm0	# c + term_i
	vaddpd	%ymm3, %ymm0, %ymm0	# + term_j
	vaddpd	%ymm5, %ymm0, %ymm0	# + term_k
	vmovupd	%ymm0, (%rdx,%rcx)	# dst[i][j][k]
	addq	$32, %rdx
	decq	%rbp
	jnz	.Lk_vec

.Ltail_setup:
	movq	%rbx, %rbp
	andq	$3, %rbp		# m % 4 scalar iterations
	jz	.Lrow_done

	.p2align 4
.Lk_scalar:
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rdx,%r10), %xmm1
	vmovsd	(%rdx,%r11), %xmm2
	vmovsd	(%rdx,%r8), %xmm3
	vmovsd	(%rdx,%r9), %xmm4
	vmovsd	8(%rdx), %xmm5
	vmovsd	-8(%rdx), %xmm6
	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vsubsd	%xmm7, %xmm3, %xmm3
	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm12, %xmm3, %xmm3
	vmulsd	%xmm12, %xmm5, %xmm5
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rcx)
	addq	$8, %rdx
	decq	%rbp
	jnz	.Lk_scalar

.Lrow_done:
	addq	%r8, %rax		# next j row
	decq	%rsi
	jnz	.Lj_loop
	addq	%r10, %r13		# next i slab
	decq	%rdi
	jnz	.Li_loop

	xchgq	%r14, %r15		# swap src/dst for next half-step
	decq	%r12
	jnz	.Lhalfstep

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.double	0.125
