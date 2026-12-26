	.text
	.globl	gemm
	.type	gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
#
# BUG FIX vs previous version: xmm0/xmm1 are the low halves of
# ymm0/ymm1.  The vector code uses ymm0-ymm3 as scratch, so every
# write to ymm0/ymm1 silently destroyed alpha (xmm0) and beta
# (xmm1); the scalar tail then multiplied by garbage whenever any
# 4-wide block had run.  alpha/beta are now captured ONCE into
# ymm4/ymm5 before any ymm0-ymm3 write, and only those copies are
# used afterwards (their low lanes, xmm4/xmm5, serve the scalar
# tail).  ymm4/ymm5 are never written again.
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	0(,%rsi,8), %r13	# r13 = nj * 8 = row stride of B and C (bytes)
	leaq	0(,%rdx,8), %r14	# r14 = nk * 8 = row stride of A (bytes)
	movq	%rsi, %r15
	andq	$-4, %r15		# r15 = nj & -4 = vector-loop column limit

	# Latch alpha/beta into ymm4/ymm5 BEFORE touching ymm0-ymm3.
	vbroadcastsd	%xmm0, %ymm4	# ymm4 = alpha in all 4 lanes
	vbroadcastsd	%xmm1, %ymm5	# ymm5 = beta  in all 4 lanes

	movq	%r8, %rbx		# rbx = &A[i][0]
	movq	%rcx, %rbp		# rbp = &C[i][0]
	xorl	%eax, %eax		# i = 0
	testq	%rdi, %rdi
	jle	.Ldone

# ---- outer loop over i ----
.Louter:
	xorl	%r10d, %r10d		# j = 0

# ---- vectorized loop over j, 4 columns per block ----
.Lvtest:
	cmpq	%r15, %r10
	jge	.Lstest

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	leaq	(%r9,%r10,8), %r12	# r12 = &B[0][j]
	xorl	%r11d, %r11d		# k = 0
.Lkvtest:
	cmpq	%rdx, %r11
	jge	.Lvstore
	vbroadcastsd	(%rbx,%r11,8), %ymm1	# ymm1 = A[i][k]
	vmulpd	(%r12), %ymm1, %ymm2		# ymm2 = A[i][k] * B[k][j..j+3]
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%r13, %r12			# &B[k+1][j]
	incq	%r11
	jmp	.Lkvtest
.Lvstore:
	vmovupd	(%rbp,%r10,8), %ymm3		# ymm3 = C[i][j..j+3]
	vmulpd	%ymm4, %ymm0, %ymm0		# alpha * sum
	vmulpd	%ymm5, %ymm3, %ymm3		# beta * C
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp,%r10,8)
	addq	$4, %r10
	jmp	.Lvtest

# ---- scalar remainder loop over j ----
.Lstest:
	cmpq	%rsi, %r10
	jge	.Lnext

	vxorpd	%xmm2, %xmm2, %xmm2	# accumulator = 0
	leaq	(%r9,%r10,8), %r12	# r12 = &B[0][j]
	xorl	%r11d, %r11d		# k = 0
.Lkstest:
	cmpq	%rdx, %r11
	jge	.Lsstore
	vmovsd	(%rbx,%r11,8), %xmm3	# xmm3 = A[i][k]
	vmulsd	(%r12), %xmm3, %xmm3	# xmm3 = A[i][k] * B[k][j]
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	%r13, %r12		# &B[k+1][j]
	incq	%r11
	jmp	.Lkstest
.Lsstore:
	vmulsd	%xmm4, %xmm2, %xmm2	# alpha * sum  (xmm4 = low lane of ymm4)
	vmovsd	(%rbp,%r10,8), %xmm3	# xmm3 = C[i][j]
	vmulsd	%xmm5, %xmm3, %xmm3	# beta * C     (xmm5 = low lane of ymm5)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbp,%r10,8)
	incq	%r10
	jmp	.Lstest

# ---- advance to next row of A and C ----
.Lnext:
	addq	%r14, %rbx		# &A[i+1][0]
	addq	%r13, %rbp		# &C[i+1][0]
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
