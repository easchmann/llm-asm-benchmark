#
# gemver (PolyBench-style rank-2 + matvec update)
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# SysV x86-64 argument assignment:
#   n=rdi  A=rsi  u1=rdx  v1=rcx  u2=r8  v2=r9
#   alpha=xmm0  beta=xmm1
#   w=[rsp+8]  x=[rsp+16]  y=[rsp+24]  z=[rsp+32]   (before the pushes)
#
# Uses AVX/AVX2 (256-bit) vector code + scalar tails; no FMA, no AVX-512,
# no calls, no data section.
#

	.text
	.globl gemver
	.type gemver, @function
	.p2align 5
gemver:
	# -----------------------------------------------------------------
	# prologue: rbp is used as a plain GP register, so save it as well
	# after the 6 pushes: w=[rsp+56] x=[rsp+64] y=[rsp+72] z=[rsp+80]
	# -----------------------------------------------------------------
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n                (lives for whole function)
	movq	%rsi, %r13		# A base           (lives for whole function)
	movq	%r12, %r11
	shlq	$3, %r11		# row stride = 8*n (lives for whole function)

	vbroadcastsd %xmm0, %ymm7	# alpha broadcast in every lane
	vbroadcastsd %xmm1, %ymm4	# beta  broadcast in every lane

	# =================================================================
	# Phase 1:  A[i*n+j] = ((A[i*n+j] + u1[i]*v1[j]) + u2[i]*v2[j])
	# =================================================================
	movq	%rdx, %rbx		# u1 walking pointer
	movq	%rcx, %r14		# v1 base
	movq	%r8,  %rbp		# u2 walking pointer
	movq	%r9,  %r15		# v2 base
	movq	%r12, %r10
	andq	$-4, %r10		# n4 = n & ~3 (vector bound)
	movq	%r13, %rsi		# walking row pointer into A
	movq	%r12, %rcx		# rows remaining

	.p2align 4
.L_rows1:
	vbroadcastsd (%rbx), %ymm5	# u1[i]
	vbroadcastsd (%rbp), %ymm6	# u2[i]

	xorq	%rax, %rax		# j = 0
	jmp	.L_chkv1

	.p2align 4
.L_vec1:
	vmovupd	(%rsi,%rax,8), %ymm0		# A[i,j..j+3]
	vmovupd	(%r14,%rax,8), %ymm1		# v1[j..j+3]
	vmulpd	%ymm5, %ymm1, %ymm1		# u1[i]*v1[j]
	vaddpd	%ymm0, %ymm1, %ymm0		# A + u1*v1
	vmovupd	(%r15,%rax,8), %ymm1		# v2[j..j+3]
	vmulpd	%ymm6, %ymm1, %ymm1		# u2[i]*v2[j]
	vaddpd	%ymm0, %ymm1, %ymm0		# + u2*v2
	vmovupd	%ymm0, (%rsi,%rax,8)
	addq	$4, %rax
.L_chkv1:
	cmpq	%r10, %rax
	jb	.L_vec1

	cmpq	%r12, %rax			# scalar tail j = n4..n-1
	jae	.L_next1
	.p2align 4
.L_sca1:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1		# u1[i]*v1[j]
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1		# u2[i]*v2[j]
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.L_sca1

.L_next1:
	addq	%r11, %rsi			# next row of A
	addq	$8, %rbx			# u1[i+1]
	addq	$8, %rbp			# u2[i+1]
	decq	%rcx
	jnz	.L_rows1

	# =================================================================
	# Phase 2a:  x[j] = x[j] + ((beta*A[i*n+j])*y[i])
	# =================================================================
	movq	64(%rsp), %rdi			# x base (kept for phase 3)
	movq	72(%rsp), %r15			# y walking pointer
	movq	%r12, %r10
	andq	$-4, %r10			# n4
	movq	%r13, %rsi			# walking row pointer into A
	movq	%r12, %rcx			# rows remaining

	.p2align 4
.L_rows2:
	vbroadcastsd (%r15), %ymm5		# y[i]

	xorq	%rax, %rax
	jmp	.L_chkv2

	.p2align 4
.L_vec2:
	vmovupd	(%rsi,%rax,8), %ymm0		# A[i,j..j+3]
	vmulpd	%ymm4, %ymm0, %ymm0		# beta*A
	vmulpd	%ymm5, %ymm0, %ymm0		# *y[i]
	vaddpd	(%rdi,%rax,8), %ymm0, %ymm0	# + x[j]
	vmovupd	%ymm0, (%rdi,%rax,8)
	addq	$4, %rax
.L_chkv2:
	cmpq	%r10, %rax
	jb	.L_vec2

	cmpq	%r12, %rax
	jae	.L_next2
	.p2align 4
.L_sca2:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0		# beta*A
	vmulsd	%xmm5, %xmm0, %xmm0		# *y[i]
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0	# + x[j]
	vmovsd	%xmm0, (%rdi,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.L_sca2

.L_next2:
	addq	%r11, %rsi
	addq	$8, %r15				# y[i+1]
	decq	%rcx
	jnz	.L_rows2

	# =================================================================
	# Phase 2b:  x[j] = x[j] + z[j]
	# =================================================================
	movq	80(%rsp), %r15			# z base
	xorq	%rax, %rax
	jmp	.L_chkz

	.p2align 4
.L_vecz:
	vmovupd	(%rdi,%rax,8), %ymm0
	vaddpd	(%r15,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	addq	$4, %rax
.L_chkz:
	cmpq	%r10, %rax			# r10 still holds n4
	jb	.L_vecz

	cmpq	%r12, %rax
	jae	.L_phase3
	.p2align 4
.L_scaz:
	vmovsd	(%rdi,%rax,8), %xmm0
	vaddsd	(%r15,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.L_scaz

.L_phase3:
	# =================================================================
	# Phase 3:  w[i] = w[i] + sum_j ((alpha*A[i*n+j])*x[j])
	# =================================================================
	movq	56(%rsp), %r15			# w walking pointer
	movq	%r12, %r10
	andq	$-16, %r10			# n16 = n & ~15
	movq	%r12, %rbx
	andq	$-4, %rbx			# n4  = n & ~3
	movq	%r13, %rsi			# walking row pointer into A
	movq	%r12, %rcx			# rows remaining

	.p2align 4
.L_rows3:
	vxorpd	%ymm0, %ymm0, %ymm0		# 4 accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm6, %ymm6, %ymm6		# scalar-tail accumulator

	xorq	%rax, %rax			# j = 0
	jmp	.L_chku3

	.p2align 4
.L_unroll3:					# 16 doubles per iteration
	vmovupd	(%rsi,%rax,8), %ymm5
	vmulpd	%ymm7, %ymm5, %ymm5		# alpha*A
	vmulpd	(%rdi,%rax,8), %ymm5, %ymm5	# *x
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm5
	vmulpd	%ymm7, %ymm5, %ymm5
	vmulpd	32(%rdi,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm5
	vmulpd	%ymm7, %ymm5, %ymm5
	vmulpd	64(%rdi,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm5
	vmulpd	%ymm7, %ymm5, %ymm5
	vmulpd	96(%rdi,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$16, %rax
.L_chku3:
	cmpq	%r10, %rax
	jb	.L_unroll3

	jmp	.L_chkv3			# 4-wide cleanup
	.p2align 4
.L_vec3:
	vmovupd	(%rsi,%rax,8), %ymm5
	vmulpd	%ymm7, %ymm5, %ymm5
	vmulpd	(%rdi,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$4, %rax
.L_chkv3:
	cmpq	%rbx, %rax
	jb	.L_vec3

	cmpq	%r12, %rax			# scalar tail j = n4..n-1
	jae	.L_red3
	.p2align 4
.L_sca3:
	vmovsd	(%rsi,%rax,8), %xmm5
	vmulsd	%xmm7, %xmm5, %xmm5		# alpha*A
	vmulsd	(%rdi,%rax,8), %xmm5, %xmm5	# *x
	vaddsd	%xmm5, %xmm6, %xmm6
	incq	%rax
	cmpq	%r12, %rax
	jb	.L_sca3

.L_red3:					# horizontal reduction
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# vector sum
	vaddsd	%xmm6, %xmm0, %xmm0		# + scalar tail
	vaddsd	(%r15), %xmm0, %xmm0		# + w[i]
	vmovsd	%xmm0, (%r15)			# store w[i]

	addq	%r11, %rsi
	addq	$8, %r15
	decq	%rcx
	jnz	.L_rows3

	# -----------------------------------------------------------------
	# epilogue
	# -----------------------------------------------------------------
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
