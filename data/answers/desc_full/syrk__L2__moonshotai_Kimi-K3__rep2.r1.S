	.text
	.globl	syrk
	.type	syrk, @function
# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#   n     = %rdi
#   m     = %rsi
#   alpha = %xmm0
#   beta  = %xmm1
#   C     = %rdx
#   A     = %rcx
#
# C = alpha*A*A^T + beta*C on the lower triangle (j <= i) only.
# For each row i, compute 4 dot products (A[i] vs A[j..j+3]) in
# parallel with AVX, reduce them together, and store a 4-wide update.
# The scalar remainder over k uses SEPARATE xmm accumulators, merged
# with vaddpd, because vaddsd on an xmm zeroes the upper 128 bits of
# the ymm register and would destroy the vector partial sums.
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbx
	shlq	$3, %rbx			# rbx = m*8 (row stride of A)
	movq	%rdi, %rbp
	shlq	$3, %rbp			# rbp = n*8 (row stride of C)

	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, -8(%rsp)			# m rounded down to multiple of 4

	vbroadcastsd	%xmm0, %ymm12		# alpha in all lanes
	vbroadcastsd	%xmm1, %ymm13		# beta  in all lanes

	xorl	%r8d, %r8d			# i = 0
	movq	%rcx, %r9			# r9  = &A[i][0]
	movq	%rdx, %r10			# r10 = &C[i][0]

.Li_loop:
	cmpq	%r8, %rdi
	jle	.Ldone				# if n <= i, finished

	xorl	%r11d, %r11d			# j = 0
	movq	%rcx, %r12			# r12 = &A[j][0]

# ---- C[i][j..j+3] while j+3 <= i ----------------------------------------
.Lblock_loop:
	leaq	3(%r11), %rax
	cmpq	%r8, %rax
	jg	.Ltail_j			# j+3 > i -> row remainder

	leaq	(%r12,%rbx), %r13		# &A[j+1][0]
	leaq	(%r13,%rbx), %r14		# &A[j+2][0]
	leaq	(%r14,%rbx), %r15		# &A[j+3][0]

	vxorpd	%ymm0, %ymm0, %ymm0		# acc row j
	vxorpd	%ymm1, %ymm1, %ymm1		# acc row j+1
	vxorpd	%ymm2, %ymm2, %ymm2		# acc row j+2
	vxorpd	%ymm3, %ymm3, %ymm3		# acc row j+3

	xorl	%eax, %eax			# k = 0
.Lk_vec:
	cmpq	-8(%rsp), %rax
	jge	.Lk_vec_done
	vmovupd	(%r9,%rax,8), %ymm4		# A[i][k..k+3]
	vmovupd	(%r12,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	(%r13,%rax,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	(%r14,%rax,8), %ymm7
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmovupd	(%r15,%rax,8), %ymm8
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	$4, %rax
	jmp	.Lk_vec
.Lk_vec_done:

	# scalar tail over k (m mod 4): separate scalar accumulators,
	# because vaddsd would zero the upper lanes of ymm0..ymm3
	vxorpd	%xmm9, %xmm9, %xmm9
	vxorpd	%xmm10, %xmm10, %xmm10
	vxorpd	%xmm11, %xmm11, %xmm11
	vxorpd	%xmm14, %xmm14, %xmm14
.Lk_rem:
	cmpq	%rsi, %rax
	jge	.Lk_rem_done
	vmovsd	(%r9,%rax,8), %xmm4
	vmovsd	(%r12,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm9, %xmm9
	vmovsd	(%r13,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm10, %xmm10
	vmovsd	(%r14,%rax,8), %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm11, %xmm11
	vmovsd	(%r15,%rax,8), %xmm8
	vmulsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm14, %xmm14
	incq	%rax
	jmp	.Lk_rem
.Lk_rem_done:
	vaddpd	%ymm9, %ymm0, %ymm0		# fold scalar tails into lane 0
	vaddpd	%ymm10, %ymm1, %ymm1
	vaddpd	%ymm11, %ymm2, %ymm2
	vaddpd	%ymm14, %ymm3, %ymm3

	# reduce four accumulators into ymm4 = [s0, s1, s2, s3]
	vunpcklpd	%ymm1, %ymm0, %ymm4	# [a0,b0,a2,b2]
	vunpckhpd	%ymm1, %ymm0, %ymm5	# [a1,b1,a3,b3]
	vaddpd		%ymm5, %ymm4, %ymm4
	vunpcklpd	%ymm3, %ymm2, %ymm6
	vunpckhpd	%ymm3, %ymm2, %ymm7
	vaddpd		%ymm7, %ymm6, %ymm6
	vperm2f128	$0x20, %ymm6, %ymm4, %ymm5
	vperm2f128	$0x31, %ymm6, %ymm4, %ymm7
	vaddpd		%ymm7, %ymm5, %ymm4	# [s0,s1,s2,s3]

	vmulpd	%ymm12, %ymm4, %ymm4		# alpha * sums
	vmovupd	(%r10,%r11,8), %ymm5		# C[i][j..j+3]
	vmulpd	%ymm13, %ymm5, %ymm5		# beta * C
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r10,%r11,8)

	addq	$4, %r11
	leaq	(%r12,%rbx,4), %r12		# advance 4 rows of A
	jmp	.Lblock_loop

# ---- remaining entries of row i: one dot product per j -------------------
.Ltail_j:
	cmpq	%r8, %r11
	jg	.Lnext_i			# while j <= i

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax			# k = 0
.Ltk_vec:
	cmpq	-8(%rsp), %rax
	jge	.Ltk_vec_done
	vmovupd	(%r9,%rax,8), %ymm4
	vmovupd	(%r12,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ltk_vec
.Ltk_vec_done:
	vxorpd	%xmm9, %xmm9, %xmm9		# scalar tail accumulator
.Ltk_rem:
	cmpq	%rsi, %rax
	jge	.Ltk_rem_done
	vmovsd	(%r9,%rax,8), %xmm4
	vmovsd	(%r12,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm9, %xmm9
	incq	%rax
	jmp	.Ltk_rem
.Ltk_rem_done:
	vaddpd	%ymm9, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1	# horizontal sum of ymm0
	vaddpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0	# s = A[i][:].A[j][:]

	vmulsd	%xmm12, %xmm0, %xmm0		# alpha * s
	vmovsd	(%r10,%r11,8), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1		# beta * C[i][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%r11,8)

	incq	%r11
	addq	%rbx, %r12			# next row of A
	jmp	.Ltail_j

.Lnext_i:
	incq	%r8
	addq	%rbx, %r9			# &A[i+1][0]
	addq	%rbp, %r10			# &C[i+1][0]
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
