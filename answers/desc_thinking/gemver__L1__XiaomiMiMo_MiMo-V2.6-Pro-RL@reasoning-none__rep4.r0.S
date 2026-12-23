	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Argument registers (System V AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A          (not used; we use the stack copy)
#   rdx  = u1
#   rcx  = v1
#   r8   = u2
#   r9   = v2
#   8(%rsp) = w
#   16(%rsp) = x
#   24(%rsp) = y
#   32(%rsp) = z
#   (%rsp)   = return address

gemver:
	# ---- Save callee-saved registers ---------------------------------
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ---- Save floating point arguments ------------------------------
	subq	$16, %rsp
	movsd	%xmm0, (%rsp)		# alpha
	movsd	%xmm1, 8(%rsp)		# beta

	# ---- Spill matrix/window arguments --------------------------------
	subq	$48, %rsp
	movq	%rdi,  8(%rsp)		# n
	movq	%rsi, 16(%rsp)		# A
	movq	%rdx, 24(%rsp)		# u1
	movq	%rcx, 32(%rsp)		# v1
	movq	%r8,  40(%rsp)		# u2
	movq	%r9,  48(%rsp)		# v2

	# ---- Spill stack arguments into registers/locals -------------------
	movq	64(%rsp), %r11		# w
	movq	72(%rsp), %r12		# x
	movq	80(%rsp), %r13		# y
	movq	88(%rsp), %r14		# z

	movq	8(%rsp), %r15		# n
	movq	16(%rsp), %r8		# A
	movq	24(%rsp), %r9		# u1
	movq	32(%rsp), %rbx		# v1

	# ---- Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
	# Registers in loop 1:
	#   r15 = n
	#   r8  = A base for current row
	#   r9  = u1
	#   rbx = v1
	#   rcx = u2 current pointer (moving forward)
	#   r10 = v2 current pointer / offset
	#   rdi = row index i
	#   rsi = column offset in bytes (0..n*8)
	#   rdx = row stride in bytes (n*8)
	#
	# Scalars per row: u1[i], u2[i] broadcast to ymm7, ymm8 (also in xmm).
	# Main vector math uses ymm0..ymm5 and vtor ymm6.

	# Compute row stride n*8 using 32-bit ops (fits in 31 bits for
	# consistent matrices).
	movl	%r15d, %eax
	sall	$3, %eax		# eax = n * 8 (row stride in bytes)
	movl	%eax, %edx
	movslq	%eax, %rax		# rax = row stride (sign extended)

	# Prepare pointers to u2 and v2 arrays.
	movq	40(%rsp), %rcx		# u2
	movq	48(%rsp), %r10		# v2

	# Broadcast current row scalars for row 0.
	cmpl	$1, %r15d
	jl	.Ldone_loop1
	movsd	(%r9), %xmm7		# u1[i]
	movsd	(%rcx), %xmm8		# u2[i]
	vinsertf128 $1, %xmm7, %ymm7, %ymm7
	vinsertf128 $1, %xmm8, %ymm8, %ymm8

	xorl	%esi, %esi		# column byte offset = 0
	xorl	%edi, %edi		# row index i = 0


.Lrow_loop1:
	# ---- initial scalar handling for this row ------------------------
	# End of row offset in bytes = rdx (row stride).
	cmpl	$4, %r15d
	jl	.Lrow_scalar_loop1

.Lrow_vec_loop1:
	# Load v1[j..j+3], v2[j..j+3]
	vmovupd		(%rbx,%rsi), %ymm0		# v1[j..j+3]
	vmovupd		(%r10,%rsi), %ymm1		# v2[j..j+3]

	# multiplied by u1[i], u2[i]
	vmulpd		%ymm7, %ymm0, %ymm2
	vmulpd		%ymm8, %ymm1, %ymm3

	# Element-wise combine: v1*u1 + v2*u2
	vaddpd		%ymm3, %ymm2, %ymm4

	# Accumulate into A[i][j..j+3]
	vmovupd		(%r8,%rsi), %ymm5
	vaddpd		%ymm4, %ymm5, %ymm5
	vmovupd		%ymm5, (%r8,%rsi)

	addl	$32, %esi
	leal	(%rdx), %eax
	subl	$28, %eax		# last vector starts at offset <= stride-32
	cmpl	%eax, %esi
	jle	.Lrow_vec_loop1

	# Fall through to scalar remainder for the tail elements.
.Lrow_scalar_loop1:
	# Scalar loop condition: rsi < rdx (row stride in bytes)
	cmpl	%edx, %esi
	jge	.Lrow_finish

	# Compute v1[j], v2[j] and update A[i][j].
	movsd	(%rbx,%rsi), %xmm0		# v1[j]
	movsd	(%r10,%rsi), %xmm1		# v2[j]
	mulsd	%xmm7, %xmm0			# u1[i]*v1[j]
	mulsd	%xmm8, %xmm1			# u2[i]*v2[j]
	addsd	%xmm0, %xmm1
	movsd	(%r8,%rsi), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r8,%rsi)

	addl	$8, %esi
	jmp	.Lrow_scalar_loop1


.Lrow_finish:
	# Advance to next row: A += row_stride, u1++, u2++, i++
	addq	%rax, %r8
	addq	$8, %r9
	addq	$8, %rcx
	incl	%edi

	# Check whether more rows remain.
	cmpl	%r15d, %edi
	jge	.Ldone_loop1

	# Broadcast u1[i], u2[i] for the next row.
	movsd	(%r9), %xmm7
	movsd	(%rcx), %xmm8
	vinsertf128 $1, %xmm7, %ymm7, %ymm7
	vinsertf128 $1, %xmm8, %ymm8, %ymm8

	xorl	%esi, %esi
	jmp	.Lrow_loop1


.Ldone_loop1:
	# ---- Loop 2: x[i] += beta * sum_j A[j][i] * y[j] -----------------
	# Registers in loop 2:
	#   r15 = n
	#   rcx = y (moving forward)
	#   r8  = A base
	#   r9  = A pointer walking down a column
	#   r12 = x (output array)
	#   xmm7 = beta
	#   xmm8 = y[j] current
	#
	# Note: beta is stored at 24(%rsp) on the stack.
	movsd	24(%rsp), %xmm7		# beta
	movq	16(%rsp), %r8		# A
	movq	80(%rsp), %r13		# y
	movq	72(%rsp), %r12		# x

	xorl	%eax, %eax		# i = 0

.Lcol_loop2:
	# Iterate over rows j of A for fixed column i.
	# Accumulation in xmm0.
	xorpd	%xmm0, %xmm0
	movq	%r8, %r9		# start of column = A + i*8
	addq	%rax, %r9		# r9 = A + i*sizeof(double)
	movq	%r13, %rcx		# y base

	movl	%r15d, %edx
.Lrow_loop2:
	movsd	(%r9), %xmm1		# A[j][i]
	mulsd	(%rcx), %xmm1		# * y[j]
	addsd	%xmm1, %xmm0

	addq	%r15, %r9		# move down one row = + n*sizeof(double)
	addq	$8, %rcx
	decl	%edx
	jnz	.Lrow_loop2

	# x[i] += beta * accumulator
	mulsd	%xmm7, %xmm0
	movsd	(%r12,%rax), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12,%rax)

	addq	$8, %rax
	cmpq	%r15, %rax
	jl	.Lcol_loop2


	# ---- Loop 3: x[i] += z[i] ---------------------------------------
	movq	72(%rsp), %r12		# x
	movq	88(%rsp), %r14		# z

	# Process 4 elements per iteration using AVX where possible.
	movq	%r15, %rcx
.Lz_vec_prep:
	cmpq	$4, %rcx
	jl	.Lz_finish

	vmovupd		(%r12), %ymm0
	vmovupd		(%r14), %ymm1
	vaddpd		%ymm1, %ymm0, %ymm0
	vmovupd		%ymm0, (%r12)
	addq	$32, %r12
	addq	$32, %r14
	subq	$4, %rcx
	jmp	.Lz_vec_prep

.Lz_finish:
	testq	%rcx, %rcx
	jz	.Ldone_z
.Lz_scalar:
	movsd	(%r14), %xmm0
	addsd	(%r12), %xmm0
	movsd	%xmm0, (%r12)
	addq	$8, %r12
	addq	$8, %r14
	decq	%rcx
	jnz	.Lz_scalar
.Ldone_z:


	# ---- Loop 4: w[i] += alpha * sum_j A[i][j] * x[j] ----------------
	# Registers in loop 4:
	#   r15 = n
	#   r11 = w (output)
	#   r12 = x (base of x array)
	#   rcx = row index i
	#   r8  = A base pointer moving forward through rows
	#   rdx = row stride in bytes
	#
	# Load alpha into xmm7.
	movsd	16(%rsp), %xmm7		# alpha
	movq	24(%rsp), %rax		# A (restored)
	movq	%rax, %r8
	movq	72(%rsp), %r12		# x

	movq	64(%rsp), %r11		# w

	# row stride = n * 8 (recompute)
	movl	%r15d, %edx
	sall	$3, %edx		# edx = row stride bytes

	xorq	%rcx, %rcx		# i = 0

.Lrow_loop4:
	# Datum is in xmm7 (alpha).
	# Accumulate sum_j A[i][j] * x[j] in xmm0.
	xorpd	%xmm0, %xmm0
	movq	%r8, %r9		# A[i][0]
	movq	%r12, %rsi		# x[0]
	movl	%r15d, %edx		# counter (reloads edx; row stride not needed here)

	# Process 4 doubles at a time
.Lrow_inner4_vect:
	cmpl	$4, %edx
	jl	.Lrow_inner4_scalar

	vmovupd		(%r9), %ymm1		# A[i][j..j+3]
	vmovupd		(%rsi), %ymm2		# x[j..j+3]
	vmulpd		%ymm2, %ymm1, %ymm3
	vextractf128	$1, %ymm3, %xmm4	# high 128
	vaddpd		%xmm4, %xmm3, %xmm3	# horizontal reduce (2 lows)
	vhaddpd		%xmm3, %xmm3, %xmm3	# horizontal reduce (1 low)
	addsd		%xmm3, %xmm0

	addq	$32, %r9
	addq	$32, %rsi
	subl	$4, %edx
	jmp	.Lrow_inner4_vect

.Lrow_inner4_scalar:
	testl	%edx, %edx
	jz	.Lrow_finish4
.Lrow_inner4_scalar_loop:
	movsd	(%r9), %xmm1
	mulsd	(%rsi), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r9
	addq	$8, %rsi
	decl	%edx
	jnz	.Lrow_inner4_scalar_loop

.Lrow_finish4:
	# w[i] += alpha * accumulator
	mulsd	%xmm7, %xmm0
	movsd	(%r11,%rcx,8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r11,%rcx,8)

	# Advance to next row of A.
	# r8 += n*8 bytes.
	movl	%r15d, %eax
	sall	$3, %eax
	addq	%rax, %r8

	incq	%rcx
	cmpq	%r15, %rcx
	jl	.Lrow_loop4


	# ---- Restore callee-saved registers and return --------------------
	addq	$48, %rsp
	addq	$16, %rsp

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	ret

	.size gemver, .-gemver

	.section	.note.GNU,"",@progbits
