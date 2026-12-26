	.file	"gesummv.S"
	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# SysV arguments:
#   rdi = n,  xmm0 = alpha,  xmm1 = beta,
#   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
#
# The floating point evaluation order is kept identical to the C code:
# every product is rounded first, then added to the running sum in
# increasing column order, so the results are bit for bit the same as
# the reference implementation (no FMA is used).
#
# Columns are processed 4 at a time; a 4x4 transpose turns the four
# row chunks into four "column" vectors whose lanes are the four rows,
# so each lane sees its additions in strictly increasing j order.
# Rows are processed 4 at a time; leftover rows/columns use scalar code.

gesummv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	vmovsd	%xmm0, (%rsp)		# alpha
	vmovsd	%xmm1, 8(%rsp)		# beta

	movq	%rdi, %rbx		# rbx = n
	leaq	(,%rdi,8), %r12		# r12 = 8*n  (row stride in bytes)

	xorl	%edi, %edi		# rdi = number of rows already done

	# ---------------------------------------------------------------
	# main loop over groups of 4 rows
	# ---------------------------------------------------------------
.Lgroup_loop:
	leaq	4(%rdi), %r10
	cmpq	%rbx, %r10
	jg	.Lrow_tail_start	# less than 4 rows left

	# rsi = &A[i*n], rdx = &B[i*n], rcx = &tmp[i], r9 = &y[i]

	# end of the 4-column chunks for this row pair: &A[i*n] + (n&~3)*8
	movq	%rbx, %r10
	andq	$-4, %r10
	leaq	(%rsi,%r10,8), %r14

	movq	%rsi, %rax		# A column cursor (row i)
	movq	%rdx, %r11		# B column cursor (row i)
	movq	%r8,  %r13		# x column cursor

	vxorpd	%ymm14, %ymm14, %ymm14	# lane 0..3 = rows i..i+3 of tmp
	vxorpd	%ymm15, %ymm15, %ymm15	# lane 0..3 = rows i..i+3 of y

	# ---------------- 4x4 column chunks ----------------
.Lchunk_loop:
	cmpq	%r14, %rax
	jae	.Lchunk_done

	# ---- A block: 4 rows x 4 columns -------------------
	vmovupd	(%rax), %ymm0
	vmovupd	(%rax,%r12), %ymm1
	vmovupd	(%rax,%r12,2), %ymm2
	leaq	(%rax,%r12,2), %r15
	vmovupd	(%r15,%r12), %ymm3

	vunpcklpd %ymm1, %ymm0, %ymm4
	vunpckhpd %ymm1, %ymm0, %ymm5
	vunpcklpd %ymm3, %ymm2, %ymm6
	vunpckhpd %ymm3, %ymm2, %ymm7

	vperm2f128 $0x00, %ymm6, %ymm4, %ymm8	# column c0 of rows i..i+3
	vperm2f128 $0x00, %ymm7, %ymm5, %ymm9	# column c1
	vperm2f128 $0x31, %ymm6, %ymm4, %ymm10	# column c2
	vperm2f128 $0x31, %ymm7, %ymm5, %ymm11	# column c3

	vmovupd	(%r13), %ymm12			# x[c0..c3]

	# add in column order c0, c1, c2, c3
	vpermpd	$0x00, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm14, %ymm14
	vpermpd	$0x55, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm14, %ymm14
	vpermpd	$0xAA, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm14, %ymm14
	vpermpd	$0xFF, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm14, %ymm14

	# ---- B block: 4 rows x 4 columns -------------------
	vmovupd	(%r11), %ymm0
	vmovupd	(%r11,%r12), %ymm1
	vmovupd	(%r11,%r12,2), %ymm2
	leaq	(%r11,%r12,2), %r15
	vmovupd	(%r15,%r12), %ymm3

	vunpcklpd %ymm1, %ymm0, %ymm4
	vunpckhpd %ymm1, %ymm0, %ymm5
	vunpcklpd %ymm3, %ymm2, %ymm6
	vunpckhpd %ymm3, %ymm2, %ymm7

	vperm2f128 $0x00, %ymm6, %ymm4, %ymm8
	vperm2f128 $0x00, %ymm7, %ymm5, %ymm9
	vperm2f128 $0x31, %ymm6, %ymm4, %ymm10
	vperm2f128 $0x31, %ymm7, %ymm5, %ymm11

	vpermpd	$0x00, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm15, %ymm15
	vpermpd	$0x55, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm15, %ymm15
	vpermpd	$0xAA, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm15, %ymm15
	vpermpd	$0xFF, %ymm12, %ymm13
	vmulpd	%ymm13, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm15

	addq	$32, %rax
	addq	$32, %r11
	addq	$32, %r13
	jmp	.Lchunk_loop

	# ---------------- remaining 0..3 columns -------------
.Lchunk_done:
	vmovupd	%ymm14, (%rcx)		# tmp[i..i+3]
	vmovupd	%ymm15, (%r9)		# y[i..i+3]

	movq	%rbx, %r10
	andl	$3, %r10d		# leftover columns
	je	.Lgroup_combine

	vmovsd	(%rcx), %xmm0
	vmovsd	8(%rcx), %xmm1
	vmovsd	16(%rcx), %xmm2
	vmovsd	24(%rcx), %xmm3
	vmovsd	(%r9), %xmm4
	vmovsd	8(%r9), %xmm5
	vmovsd	16(%r9), %xmm6
	vmovsd	24(%r9), %xmm7

	leaq	(%rax,%r12,2), %r15	# &A[i+2] column cursor
	leaq	(%r11,%r12,2), %rbp	# &B[i+2] column cursor

.Lcol_tail_loop:
	vmovsd	(%r13), %xmm8		# x[j]

	# row i+0
	vmovsd	(%rax), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0
	vmovsd	(%r11), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4

	# row i+1
	vmovsd	(%rax,%r12), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm1, %xmm1
	vmovsd	(%r11,%r12), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm5

	# row i+2
	vmovsd	(%r15), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm2, %xmm2
	vmovsd	(%rbp), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm6, %xmm6

	# row i+3
	vmovsd	(%r15,%r12), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm3, %xmm3
	vmovsd	(%rbp,%r12), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7

	addq	$8, %rax
	addq	$8, %r11
	addq	$8, %r13
	subq	$1, %r10
	jnz	.Lcol_tail_loop

	vmovsd	%xmm0, (%rcx)
	vmovsd	%xmm1, 8(%rcx)
	vmovsd	%xmm2, 16(%rcx)
	vmovsd	%xmm3, 24(%rcx)
	vmovsd	%xmm4, (%r9)
	vmovsd	%xmm5, 8(%r9)
	vmovsd	%xmm6, 16(%r9)
	vmovsd	%xmm7, 24(%r9)

	# y = alpha*tmp + beta*y
.Lgroup_combine:
	vbroadcastsd	(%rsp), %ymm0	# alpha
	vbroadcastsd	8(%rsp), %ymm1	# beta
	vmovupd		(%rcx), %ymm2
	vmovupd		(%r9), %ymm3
	vmulpd		%ymm0, %ymm2, %ymm4
	vmulpd		%ymm1, %ymm3, %ymm5
	vaddpd		%ymm5, %ymm4, %ymm4
	vmovupd		%ymm4, (%r9)

	# advance to the next group of rows
	addq	$4, %rdi
	leaq	(%rsi,%r12,4), %rsi
	leaq	(%rdx,%r12,4), %rdx
	addq	$32, %rcx
	addq	$32, %r9
	jmp	.Lgroup_loop

	# ---------------------------------------------------------------
	# remaining 0..3 rows: scalar, in the original order
	# ---------------------------------------------------------------
.Lrow_tail_start:
	cmpq	%rbx, %rdi
	jge	.Ldone

	xorpd	%xmm0, %xmm0, %xmm0	# tmp accumulator
	xorpd	%xmm1, %xmm1, %xmm1	# y  accumulator
	movq	%r8, %r13		# x cursor
	movq	%rbx, %r10		# n columns

.Lrow_col_loop:
	vmovsd	(%rsi), %xmm2		# A[i*n + j]
	vmovsd	(%r13), %xmm3		# x[j]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rdx), %xmm2		# B[i*n + j]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r13
	subq	$1, %r10
	jnz	.Lrow_col_loop

	# y[i] = alpha*tmp + beta*y
	vmovsd	(%rsp), %xmm2		# alpha
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	8(%rsp), %xmm2		# beta
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)

	addq	$8, %rcx
	addq	$8, %r9
	incq	%rdi
	jmp	.Lrow_tail_start

	# ---------------------------------------------------------------
.Ldone:
	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
