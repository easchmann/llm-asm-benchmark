# jacobi2d.S -- 5-point Jacobi stencil (PolyBench-style), x86-64 Linux, System V
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Strategy: both half-steps of one time step are the same sweep
# "dst(interior) = 0.2 * 5-point-sum(src)", so run 2*tsteps sweeps,
# swapping src/dst (A<->B) after each sweep.  The final sweep writes A.

	.section	.rodata
	.align 8
.LCpoint2:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	leaq	(,%rsi,8), %r8		# r8  = 8*n  (row stride in bytes)
	leaq	-2(%rsi), %r13		# r13 = n-2  (last interior index, row count)
	leaq	-5(%rsi), %r14		# r14 = n-5  (max 4-wide start col; signed)
	addq	%rdi, %rdi		# rdi = 2*tsteps (sweep counter)
	je	.Ldone			# no-op if zero (contract: tsteps >= 1)
	vbroadcastsd .LCpoint2(%rip), %ymm15	# ymm15 = {0.2,0.2,0.2,0.2}

	# src = rdx (A first), dst = rcx (B first); swapped after each sweep
.Lsweep:
	movq	%rdx, %r9		# r9  = &src[i-1][0]   (i starts at 1)
	leaq	(%rdx,%r8), %r10	# r10 = &src[i][0]
	leaq	(%r10,%r8), %r11	# r11 = &src[i+1][0]
	leaq	(%rcx,%r8), %rbx	# rbx = &dst[i][0]
	movq	%r13, %rax		# rax = n-2  (interior rows remaining)

	# ---- one row: i in 1 .. n-2 ----
.Lrow:
	movl	$1, %r12d		# j = 1 (first interior column)

	cmpq	%r14, %r12		# vector loop runs while j <= n-5 (signed)
	jg	.Ltail_test
	.p2align 4
# ---- vector body: 4 doubles per iteration ----
.Lvec4:
	vmovupd	(%r10,%r12,8), %ymm0	# src[i][j]
	vmovupd	-8(%r10,%r12,8), %ymm1	# src[i][j-1]
	vmovupd	8(%r10,%r12,8), %ymm2	# src[i][j+1]
	vmovupd	(%r11,%r12,8), %ymm3	# src[i+1][j]
	vmovupd	(%r9,%r12,8), %ymm4	# src[i-1][j]
	vaddpd	%ymm1, %ymm0, %ymm0	# keep C left-to-right sum order:
	vaddpd	%ymm2, %ymm0, %ymm0	# (((c + left) + right) + down) + up
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0	# * 0.2
	vmovupd	%ymm0, (%rbx,%r12,8)	# dst[i][j]
	addq	$4, %r12
	cmpq	%r14, %r12
	jle	.Lvec4

.Ltail_test:
	cmpq	%r13, %r12		# scalar tail runs while j <= n-2
	jg	.Lrow_done
# ---- scalar tail: 0..3 leftover columns ----
.Lscalar:
	vmovsd	(%r10,%r12,8), %xmm0	# src[i][j]
	vmovsd	-8(%r10,%r12,8), %xmm1	# src[i][j-1]
	vmovsd	8(%r10,%r12,8), %xmm2	# src[i][j+1]
	vmovsd	(%r11,%r12,8), %xmm3	# src[i+1][j]
	vmovsd	(%r9,%r12,8), %xmm4	# src[i-1][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0	# low lane of ymm15 is also 0.2
	vmovsd	%xmm0, (%rbx,%r12,8)
	incq	%r12
	cmpq	%r13, %r12
	jle	.Lscalar

.Lrow_done:
	addq	%r8, %r9		# advance all row pointers by one row
	addq	%r8, %r10
	addq	%r8, %r11
	addq	%r8, %rbx
	decq	%rax
	jne	.Lrow

	# ---- end of sweep: swap src <-> dst (rax is dead here) ----
	movq	%rdx, %rax
	movq	%rcx, %rdx
	movq	%rax, %rcx
	decq	%rdi
	jne	.Lsweep

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
