	.text
	.globl syrk
	.type syrk, @function

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta

	# Save callee-saved registers: rbx, r12, r13, r14, r15
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# m in rsi. Compute rbx = m & ~3 (largest multiple of 4 <= m)
	movq	%rsi, %rbx
	andl	$-4, %ebx

	# r12 = C (base pointer)
	movq	%rdx, %r12

	# r13 = A (base pointer)
	movq	%rcx, %r13

	# r14 = n (loop bound for i)
	movq	%rdi, %r14

	# r15 = m (loop bound for k)
	movq	%rsi, %r15

	# r8 = i (row index for C and A row i)
	movq	$0, %r8

	# m_bytes = m * 8 (stride for A rows)
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r9

	# n_bytes = n * 8 (stride for C rows)
	movq	%rdi, %rax
	shlq	$3, %rax
	movq	%rax, %r10

	# alpha in xmm0, beta in xmm1 - preserve these
	# We need to keep alpha and beta throughout, but we use xmm2-xmm7 for computation
	# Save alpha to xmm2, beta to xmm3 temporarily? No, let's use memory or careful register use.
	# Actually, let's save alpha and beta to stack or use different approach.
	# Let's use: xmm0=alpha, xmm1=beta (keep as is)
	# ymm2 = accumulator for dot product
	# xmm4, xmm5 for temp

.Lrow_loop:
	cmpq	%r14, %r8
	jge	.Ldone

	# row_i of A = r13 + r8 * m * 8
	# r11 = &A[i][0]
	movq	%r13, %r11
	imulq	%r8, %r9
	addq	%r9, %r11

	# row_i of C = r12 + r8 * n * 8
	# rax = &C[i][0]
	movq	%r12, %rax
	imulq	%r8, %r10
	addq	%r10, %rax

	# j loop: j from 0 to i
	movq	$0, %r11  # Wait, I reused r11. Let me use different registers.

	# Let me restart register allocation:
	# r8 = i
	# r12 = C base, r13 = A base
	# r14 = n, r15 = m
	# r9 = m*8, r10 = n*8
	# r11 = &A[i][0] (current row i of A)
	# rax = &C[i][0] (current row i of C)
	# rcx = j (inner loop counter)
	# rdx = &A[j][0]
	# rbx = m & ~3

	# Recompute r11 and rax properly:
	movq	%r13, %r11
	imulq	%r8, %r9
	addq	%r9, %r11    # r11 = &A[i][0]

	movq	%r12, %rax
	imulq	%r8, %r10
	addq	%r10, %rax   # rax = &C[i][0]

	# j from 0 to i (inclusive)
	movq	$0, %rcx

.Lcol_loop:
	cmpq	%r8, %rcx
	jg	.Lnext_row

	# Compute dot = sum_k A[i][k] * A[j][k]
	# &A[j][0] = r13 + rcx * m * 8
	movq	%r13, %rdx
	imulq	%rcx, %r9
	addq	%r9, %rdx    # rdx = &A[j][0]

	# r11 = &A[i][0], rdx = &A[j][0]
	# k from 0 to m

	# Clear accumulator
	vxorps	%ymm2, %ymm2, %ymm2

	movq	$0, %rax   # k counter (temporarily using rax)

	# Vector part: k < rbx (m & ~3)
.Lvec_loop:
	cmpq	%rbx, %rax
	jge	.Lscalar_part

	# Load 4 doubles from A[i] and A[j]
	vmovupd	(%r11, %rax, 8), %ymm3
	vmovupd	(%rdx, %rax, 8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Lvec_loop

.Lscalar_part:
	# Scalar tail: k < m
.Lscalar_tail:
	cmpq	%r15, %rax
	jge	.Lreduce

	vmovsd	(%r11, %rax, 8), %xmm4
	vmovsd	(%rdx, %rax, 8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	addq	$1, %rax
	jmp	.Lscalar_tail

.Lreduce:
	# Reduce ymm2 to scalar sum
	# ymm2 = [x0, x1, x2, x3]
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2
	# xmm2 = [x0+x2, x1+x3]
	vpermilpd	$0x55, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	# xmm2[0] = total sum

	# C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] is at rax + 8*j = rax + rcx*8
	vmovsd	(%rax, %rcx, 8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4      # beta * C[i][j]
	vmulsd	%xmm0, %xmm2, %xmm5      # alpha * dot
	vaddsd	%xmm5, %xmm4, %xmm4      # sum
	vmovsd	%xmm4, (%rax, %rcx, 8)

	# j++
	addq	$1, %rcx
	jmp	.Lcol_loop

.Lnext_row:
	# i++
	addq	$1, %r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size syrk, .-syrk
