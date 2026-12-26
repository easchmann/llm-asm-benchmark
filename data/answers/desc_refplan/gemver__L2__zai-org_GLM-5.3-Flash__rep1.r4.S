# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes, in order:
#   1. A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2. x[c]    += beta * (A^T y)[c]   (per row: x[c] += beta*y[r]*A[r][c])
#   3. x[c]    += z[c]
#   4. w[i]    += alpha * dot(A row i, updated x)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# AVX (256-bit), no AVX-512, no calls.

	.text
	.globl gemver
	.p2align 4
gemver:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rax			# scratch stack slot, used to hold beta

	# Stack arguments (after return address and 6 pushed regs):
	#   w at 56(%rsp), x at 64(%rsp), y at 72(%rsp), z at 80(%rsp)
	movq 56(%rsp), %r10		# r10 = w
	movq 64(%rsp), %r11		# r11 = x
	movq 72(%rsp), %rbx		# rbx = y
	movq 80(%rsp), %r12		# r12 = z

	movsd %xmm1, (%rsp)		# store beta to memory (plain AVX broadcast below)
	vbroadcastsd (%rsp), %ymm3	# ymm3 = beta in all four lanes

	movq %rdi, %r15
	andq $-4, %r15			# r15 = 4*(n/4), element count of vector loops

	# -----------------------------------------------------------------
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# r13 -> current row of A, r14 = row index i, rax = column index j.
	# -----------------------------------------------------------------
	xorl %r14d, %r14d
	movq %rsi, %r13
.Ls1_row:
	vbroadcastsd (%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm7	# u2[i]
	xorl %eax, %eax
.Ls1_vec:
	cmpq %r15, %rax
	jae .Ls1_tail
	vmovupd (%r13,%rax,8), %ymm4		# A[i][j..j+3]
	vmovupd (%rcx,%rax,8), %ymm5		# v1[j..j+3]
	vmovupd (%r9,%rax,8), %ymm6		# v2[j..j+3]
	vmulpd %ymm2, %ymm5, %ymm5		# v1 * u1[i]
	vaddpd %ymm5, %ymm4, %ymm4
	vmulpd %ymm7, %ymm6, %ymm6		# v2 * u2[i]
	vaddpd %ymm6, %ymm4, %ymm4
	vmovupd %ymm4, (%r13,%rax,8)
	addq $4, %rax
	jmp .Ls1_vec
.Ls1_tail:
	cmpq %rdi, %rax
	jae .Ls1_next
	vmovsd (%rcx,%rax,8), %xmm5		# v1[j]
	vmulsd %xmm2, %xmm5, %xmm5		# v1[j]*u1[i]
	vmovsd (%r9,%rax,8), %xmm6		# v2[j]
	vmulsd %xmm7, %xmm6, %xmm6		# v2[j]*u2[i]
	vaddsd %xmm6, %xmm5, %xmm5
	vaddsd (%r13,%rax,8), %xmm5, %xmm5	# + A[i][j]
	vmovsd %xmm5, (%r13,%rax,8)
	incq %rax
	jmp .Ls1_tail
.Ls1_next:
	leaq (%r13,%rdi,8), %r13		# next row of A
	incq %r14
	cmpq %rdi, %r14
	jb .Ls1_row

	# -----------------------------------------------------------------
	# Step 2: x[c] += beta * A[r][c] * y[r]   (row by row)
	# -----------------------------------------------------------------
	xorl %r14d, %r14d
	movq %rsi, %r13
.Ls2_row:
	vbroadcastsd (%rbx,%r14,8), %ymm2	# y[r]
	vmulpd %ymm3, %ymm2, %ymm2		# t = beta * y[r]
	xorl %eax, %eax
.Ls2_vec:
	cmpq %r15, %rax
	jae .Ls2_tail
	vmovupd (%r11,%rax,8), %ymm4		# x[c..c+3]
	vmovupd (%r13,%rax,8), %ymm5		# A[r][c..c+3]
	vmulpd %ymm2, %ymm5, %ymm5		# A * t
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%r11,%rax,8)
	addq $4, %rax
	jmp .Ls2_vec
.Ls2_tail:
	cmpq %rdi, %rax
	jae .Ls2_next
	vmovsd (%r13,%rax,8), %xmm5		# A[r][c]
	vmulsd %xmm2, %xmm5, %xmm5		# A[r][c] * t
	vaddsd (%r11,%rax,8), %xmm5, %xmm5	# + x[c]
	vmovsd %xmm5, (%r11,%rax,8)
	incq %rax
	jmp .Ls2_tail
.Ls2_next:
	leaq (%r13,%rdi,8), %r13
	incq %r14
	cmpq %rdi, %r14
	jb .Ls2_row

	# -----------------------------------------------------------------
	# Step 3: x[c] += z[c]
	# -----------------------------------------------------------------
	xorl %eax, %eax
.Ls3_vec:
	cmpq %r15, %rax
	jae .Ls3_tail
	vmovupd (%r11,%rax,8), %ymm4
	vaddpd (%r12,%rax,8), %ymm4, %ymm4
	vmovupd %ymm4, (%r11,%rax,8)
	addq $4, %rax
	jmp .Ls3_vec
.Ls3_tail:
	cmpq %rdi, %rax
	jae .Ls3_done
	vmovsd (%r12,%rax,8), %xmm4		# z[c]
	vaddsd (%r11,%rax,8), %xmm4, %xmm4	# + x[c]
	vmovsd %xmm4, (%r11,%rax,8)
	incq %rax
	jmp .Ls3_tail
.Ls3_done:

	# -----------------------------------------------------------------
	# Step 4: w[i] += alpha * dot(A row i, final x)
	# Vector accumulator in ymm6, separate scalar accumulator (xmm8)
	# for the tail elements; both are reduced exactly once per row.
	# -----------------------------------------------------------------
	xorl %r14d, %r14d
	movq %rsi, %r13
.Ls4_row:
	vxorpd %ymm6, %ymm6, %ymm6		# 4-lane vector accumulator
	vxorpd %xmm8, %xmm8, %xmm8		# scalar (tail) accumulator
	xorl %eax, %eax
.Ls4_vec:
	cmpq %r15, %rax
	jae .Ls4_tail
	vmovupd (%r13,%rax,8), %ymm4		# A[i][c..c+3]
	vmovupd (%r11,%rax,8), %ymm5		# x[c..c+3]
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm6, %ymm6
	addq $4, %rax
	jmp .Ls4_vec
.Ls4_tail:
	cmpq %rdi, %rax
	jae .Ls4_reduce
	vmovsd (%r13,%rax,8), %xmm4		# A[i][c]
	vmulsd (%r11,%rax,8), %xmm4, %xmm4	# * x[c]
	vaddsd %xmm4, %xmm8, %xmm8
	incq %rax
	jmp .Ls4_tail
.Ls4_reduce:
	vextractf128 $1, %ymm6, %xmm7		# [v2, v3]
	vaddpd %xmm7, %xmm6, %xmm6		# [v0+v2, v1+v3]
	vunpckhpd %xmm6, %xmm6, %xmm7		# [v1+v3, v1+v3]
	vaddsd %xmm7, %xmm6, %xmm6		# v0+v1+v2+v3 (vector part only)
	vaddsd %xmm8, %xmm6, %xmm6		# + scalar tail terms
	vmulsd %xmm0, %xmm6, %xmm6		# * alpha
	vaddsd (%r10,%r14,8), %xmm6, %xmm6	# + w[i]
	vmovsd %xmm6, (%r10,%r14,8)
	leaq (%r13,%rdi,8), %r13		# next row of A
	incq %r14
	cmpq %rdi, %r14
	jb .Ls4_row

	vzeroupper
	popq %rax
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
	.type gemver, @function
