	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64 argument registers:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Computes, for 0 <= j <= i < n:
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# Only the lower triangle of C (incl. diagonal) is touched.
#
# Register plan:
#   rbx  = i (row index)                r9  = m*8 (A row stride, bytes)
#   rbp  = j (column index)             r10 = n*8 (C row stride, bytes)
#   r13  = &A[i][0] (walks rows)        r8  = (m*8) & -32 (vector byte limit)
#   r14  = &C[i][0] (walks rows)        rax = k*8 (byte offset within a row)
#   r15  = &A[j][0] (rewound each row)
#   ymm4 = dot accumulator -> scalar dot
#   ymm5/xmm5 = load/reduction/C temporary
#   xmm0 = alpha (preserved), xmm1 = beta (preserved)

syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	0(,%rsi,8), %r9		# r9  = m * 8
	leaq	0(,%rdi,8), %r10	# r10 = n * 8
	movq	%r9, %r8
	andq	$-32, %r8		# r8  = 32 * floor(m/4)

	movq	%rcx, %r13		# r13 = &A[0][0]
	movq	%rdx, %r14		# r14 = &C[0][0]
	xorl	%ebx, %ebx		# i = 0

.Lrow_loop:
	cmpq	%rdi, %rbx
	jae	.Ldone			# while (i < n)

	xorl	%ebp, %ebp		# j = 0
	movq	%rcx, %r15		# r15 = &A[0][0]

.Lcol_loop:
	# ---- Phase A: vector dot product over k (4 doubles/iter) ----
	vxorpd	%ymm4, %ymm4, %ymm4	# accumulator = 0.0
	xorl	%eax, %eax		# k byte offset = 0
	.p2align 4
.Lkvec_loop:
	cmpq	%r8, %rax
	jae	.Lkvec_done		# top-tested: may run 0 times
	vmovupd	(%r13,%rax), %ymm5	# A[i][k..k+3]
	vmulpd	(%r15,%rax), %ymm5, %ymm5 # * A[j][k..k+3]
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$32, %rax
	jmp	.Lkvec_loop
.Lkvec_done:

	# ---- Phase B: horizontal reduction of ymm4 to scalar xmm4 ----
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4	# lane0+lane2, lane1+lane3
	vhaddpd	%xmm4, %xmm4, %xmm4	# low double = full 4-lane sum

	# ---- Phase C: scalar tail (m mod 4 elements, 0..3 iters) ----
.Lktail_loop:
	cmpq	%r9, %rax
	jae	.Lktail_done
	vmovsd	(%r13,%rax), %xmm5	# A[i][k]
	vmulsd	(%r15,%rax), %xmm5, %xmm5 # * A[j][k]
	vaddsd	%xmm5, %xmm4, %xmm4
	addq	$8, %rax
	jmp	.Lktail_loop
.Lktail_done:

	# ---- C[i][j] = beta * C[i][j] + alpha * dot ----
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * dot
	vmovsd	(%r14,%rbp,8), %xmm5	# old C[i][j]
	vmulsd	%xmm1, %xmm5, %xmm5	# beta * C[i][j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rbp,8)	# store (only j <= i ever reached)

	addq	%r9, %r15		# r15 = &A[j+1][0]
	incq	%rbp			# j++
	cmpq	%rbx, %rbp
	jbe	.Lcol_loop		# while (j <= i)

	addq	%r9, %r13		# r13 = &A[i+1][0]
	addq	%r10, %r14		# r14 = &C[i+1][0]
	incq	%rbx			# i++
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
