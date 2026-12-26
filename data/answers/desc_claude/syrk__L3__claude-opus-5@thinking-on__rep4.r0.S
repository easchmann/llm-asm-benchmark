	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C   (n x n, row-major)
#   rcx = A   (n x m, row-major)
#
# for i in [0,n):
#   for j in [0,i]:
#     C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]

syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	js	.Ldone

	vmovapd	%xmm0, %xmm8		# alpha
	vmovapd	%xmm1, %xmm9		# beta

	movq	%rdi, %r8		# n
	movq	%rsi, %r9		# m

	movq	%r9, %r13
	shlq	$3, %r13		# r13 = m*8   (row stride of A, bytes)
	movq	%r13, %r14
	andq	$-64, %r14		# r14 = floor(m/8)*64  (8-wide limit)
	movq	%r13, %r15
	andq	$-32, %r15		# r15 = floor(m/4)*32  (4-wide limit)

	xorq	%rbx, %rbx		# i = 0
	movq	%rdx, %r10		# r10 = &C[i*n]
	movq	%rcx, %r11		# r11 = &A[i*m]

# ---------------------------------------------------------------- i loop
.Li_loop:
	movq	%rcx, %r12		# r12 = &A[j*m]      , j = 0
	leaq	(%rcx,%r13), %rsi	# rsi = &A[(j+1)*m]
	xorq	%rbp, %rbp		# j = 0

# ------------------------------------------- two j's at a time
.Lj2_cond:
	leaq	1(%rbp), %rax
	cmpq	%rbx, %rax
	jg	.Lj1_check		# j+1 > i  -> no full pair left

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	xorq	%rax, %rax		# k offset in bytes

.Lk8_2:
	cmpq	%r14, %rax
	jge	.Lk8_2_end
	vmovupd	(%r11,%rax), %ymm2
	vmovupd	32(%r11,%rax), %ymm3
	vmulpd	(%r12,%rax), %ymm2, %ymm4
	vmulpd	32(%r12,%rax), %ymm3, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	(%rsi,%rax), %ymm2, %ymm4
	vmulpd	32(%rsi,%rax), %ymm3, %ymm5
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm7, %ymm7
	addq	$64, %rax
	jmp	.Lk8_2
.Lk8_2_end:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm6, %ymm6

.Lk4_2:
	cmpq	%r15, %rax
	jge	.Lk4_2_end
	vmovupd	(%r11,%rax), %ymm2
	vmulpd	(%r12,%rax), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	(%rsi,%rax), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	addq	$32, %rax
	jmp	.Lk4_2
.Lk4_2_end:
	# horizontal reductions
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vextractf128 $1, %ymm6, %xmm2
	vaddpd	%xmm2, %xmm6, %xmm6
	vhaddpd	%xmm6, %xmm6, %xmm6

.Lk1_2:
	cmpq	%r13, %rax
	jge	.Lk1_2_end
	vmovsd	(%r11,%rax), %xmm2
	vmulsd	(%r12,%rax), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	(%rsi,%rax), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6
	addq	$8, %rax
	jmp	.Lk1_2
.Lk1_2_end:

	vmulsd	%xmm8, %xmm0, %xmm0	# alpha*dot(i,j)
	vmulsd	%xmm8, %xmm6, %xmm6	# alpha*dot(i,j+1)
	vmovsd	(%r10,%rbp,8), %xmm2
	vmulsd	%xmm9, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rbp,8)
	vmovsd	8(%r10,%rbp,8), %xmm2
	vmulsd	%xmm9, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	vmovsd	%xmm6, 8(%r10,%rbp,8)

	addq	$2, %rbp
	leaq	(%r12,%r13,2), %r12
	leaq	(%rsi,%r13,2), %rsi
	jmp	.Lj2_cond

# ------------------------------------------- possible single leftover j
.Lj1_check:
	cmpq	%rbx, %rbp
	jg	.Li_next

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	xorq	%rax, %rax

.Lk8_1:
	cmpq	%r14, %rax
	jge	.Lk8_1_end
	vmovupd	(%r11,%rax), %ymm2
	vmovupd	32(%r11,%rax), %ymm3
	vmulpd	(%r12,%rax), %ymm2, %ymm4
	vmulpd	32(%r12,%rax), %ymm3, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$64, %rax
	jmp	.Lk8_1
.Lk8_1_end:
	vaddpd	%ymm1, %ymm0, %ymm0

.Lk4_1:
	cmpq	%r15, %rax
	jge	.Lk4_1_end
	vmovupd	(%r11,%rax), %ymm2
	vmulpd	(%r12,%rax), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Lk4_1
.Lk4_1_end:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0

.Lk1_1:
	cmpq	%r13, %rax
	jge	.Lk1_1_end
	vmovsd	(%r11,%rax), %xmm2
	vmulsd	(%r12,%rax), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Lk1_1
.Lk1_1_end:

	vmulsd	%xmm8, %xmm0, %xmm0
	vmovsd	(%r10,%rbp,8), %xmm2
	vmulsd	%xmm9, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rbp,8)

# ---------------------------------------------------------------- next i
.Li_next:
	leaq	(%r10,%r8,8), %r10	# C row += n
	addq	%r13, %r11		# A row += m
	incq	%rbx
	cmpq	%r8, %rbx
	jl	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
