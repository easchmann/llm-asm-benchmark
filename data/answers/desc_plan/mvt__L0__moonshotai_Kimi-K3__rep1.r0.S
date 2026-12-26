	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 arguments:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register use:
#   rbx  = n4 = n rounded down to a multiple of 4 (callee saved: pushed)
#   rax  = pointer to current row of A, advanced by 8*n bytes per outer iter
#   r10  = inner loop index (element index, scaled by 8 in addressing)
#   r11  = outer loop index
#   ymm0 = dot-product accumulator (part 1) / x2 vector (part 2)
#   ymm1 = loaded operand scratch
#   ymm2 = hsum scratch (part 1) / broadcast of y_2[j] (part 2)
#
# Part 2 note: x2 += A^T * y_2 is computed with the loops swapped
#   for j:  b = y_2[j];  for i: x2[i] += A[j][i] * b
# This is valid because the arrays are guaranteed not to overlap, and for
# each fixed i the additions into x2[i] still happen in ascending j order,
# so the per-element accumulation order matches the original code.

mvt:
	pushq	%rbx
	movq	%rdi, %rbx
	andq	$-4, %rbx		# rbx = n4 = n & ~3

	# ---------------- part 1: x1[i] += sum_j A[i][j] * y_1[j] ----
	movq	%r9, %rax		# rax = &A[0][0]
	xorl	%r11d, %r11d		# i = 0
.Lp1_row:
	cmpq	%rdi, %r11
	jge	.Lp1_done
	vxorpd	%ymm0, %ymm0, %ymm0	# dot product accumulator = 0
	xorl	%r10d, %r10d		# j = 0
.Lp1_vec:				# vector inner loop, 4 doubles at a time
	cmpq	%rbx, %r10
	jge	.Lp1_hsum
	vmovupd	(%rcx,%r10,8), %ymm1		# y_1[j..j+3]
	vmulpd	(%rax,%r10,8), %ymm1, %ymm1	# * A[i][j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Lp1_vec
.Lp1_hsum:				# horizontal sum of ymm0 -> low xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
.Lp1_rem:				# scalar remainder (j = n4 .. n-1)
	cmpq	%rdi, %r10
	jge	.Lp1_store
	vmovsd	(%rcx,%r10,8), %xmm1
	vmulsd	(%rax,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Lp1_rem
.Lp1_store:
	vaddsd	(%rsi,%r11,8), %xmm0, %xmm0	# add initial x1[i]
	vmovsd	%xmm0, (%rsi,%r11,8)
	leaq	(%rax,%rdi,8), %rax		# advance to next row of A
	incq	%r11
	jmp	.Lp1_row
.Lp1_done:

	# -------------- part 2: x2[i] += sum_j A[j][i] * y_2[j] -------
	# (loop-swapped: iterate rows j, update whole x2 vector per row)
	movq	%r9, %rax		# rax = &A[0][0]
	xorl	%r11d, %r11d		# j = 0
.Lp2_row:
	cmpq	%rdi, %r11
	jge	.Lp2_done
	vbroadcastsd	(%r8,%r11,8), %ymm2	# ymm2 = y_2[j] in all 4 lanes
	xorl	%r10d, %r10d		# i = 0
.Lp2_vec:				# vector inner loop, 4 doubles at a time
	cmpq	%rbx, %r10
	jge	.Lp2_rem
	vmovupd	(%rdx,%r10,8), %ymm0		# x2[i..i+3]
	vmovupd	(%rax,%r10,8), %ymm1		# A[j][i..i+3]
	vmulpd	%ymm2, %ymm1, %ymm1		# * y_2[j]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r10,8)		# store updated x2[i..i+3]
	addq	$4, %r10
	jmp	.Lp2_vec
.Lp2_rem:				# scalar remainder (i = n4 .. n-1)
	cmpq	%rdi, %r10
	jge	.Lp2_next
	vmovsd	(%rdx,%r10,8), %xmm0
	vmovsd	(%rax,%r10,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1		# low lane of broadcast y_2[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r10,8)
	incq	%r10
	jmp	.Lp2_rem
.Lp2_next:
	leaq	(%rax,%rdi,8), %rax		# advance to next row of A
	incq	%r11
	jmp	.Lp2_row
.Lp2_done:

	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt
