	.text
	.globl	tri_left_apply
	.type	tri_left_apply, @function

# void tri_left_apply(double *X, long cols, const double *L,
#                     double factor, long dim)
#   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
#
# For every column of X:  X <- factor * (L^T X).
# Row i of a result column is
#      factor * ( x_i + sum_{k=i+1}^{dim-1} L[k + i*dim] * x_k )
# Rows are computed from top (i=0) to bottom so that every x_k read
# still holds its original value (in-place algorithm).
#
# IMPORTANT: X is dim x cols column-major, so the byte distance between
# two columns of X is dim*8 (NOT cols*8).
#
# For a fixed row i the needed slice L[i+1 .. dim-1, i] and the slice
# x_{i+1} .. x_{dim-1} are both contiguous, so the dot product is done
# with 256-bit AVX loads.  Four columns of X are processed at a time so
# the L values are loaded only once per four result columns.

tri_left_apply:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = columns still to do
	movq	%rcx, %rsi
	shlq	$3, %rsi		# rsi = dim*8 = X column stride in bytes

	cmpq	$4, %r12
	jb	.Lsingle_setup

# ------------------------ 4 columns at a time ------------------------
# rdi, r13, r14, r15 : &x[i] of columns j, j+1, j+2, j+3
# r9                 : &L[i+1 + i*dim]  (first used entry of L column i)
# r11                : rows still to do (dim - i)
# rbx, rax           : scratch (segment byte offset / remaining length)
.Lpanel:
	leaq	(%rdi,%rsi), %r13
	leaq	(%r13,%rsi), %r14
	leaq	(%r14,%rsi), %r15
	leaq	8(%rdx), %r9
	movq	%rcx, %r11

.Lpanel_row:
	vmovsd	(%rdi), %xmm8		# acc_j   = x_i (upper lanes zeroed)
	vmovsd	(%r13), %xmm9		# acc_j+1 = x_i
	vmovsd	(%r14), %xmm10		# acc_j+2 = x_i
	vmovsd	(%r15), %xmm11		# acc_j+3 = x_i
	xorl	%ebx, %ebx		# byte offset into the segments
	leaq	-1(%r11), %rax		# rax = dot product length (dim-1-i)
	cmpq	$4, %rax
	jb	.Lpanel_reduce

.Lpanel_vec:
	vmovupd	(%r9,%rbx), %ymm3	# L[k..k+3, i]
	vmulpd	8(%rdi,%rbx), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8
	vmulpd	8(%r13,%rbx), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm9, %ymm9
	vmulpd	8(%r14,%rbx), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm10, %ymm10
	vmulpd	8(%r15,%rbx), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	addq	$32, %rbx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lpanel_vec

.Lpanel_reduce:
	vextractf128 $1, %ymm8, %xmm3
	vaddpd	%xmm3, %xmm8, %xmm8
	vextractf128 $1, %ymm9, %xmm3
	vaddpd	%xmm3, %xmm9, %xmm9
	vextractf128 $1, %ymm10, %xmm3
	vaddpd	%xmm3, %xmm10, %xmm10
	vextractf128 $1, %ymm11, %xmm3
	vaddpd	%xmm3, %xmm11, %xmm11
	vunpckhpd %xmm8, %xmm8, %xmm3
	vaddsd	%xmm3, %xmm8, %xmm8
	vunpckhpd %xmm9, %xmm9, %xmm3
	vaddsd	%xmm3, %xmm9, %xmm9
	vunpckhpd %xmm10, %xmm10, %xmm3
	vaddsd	%xmm3, %xmm10, %xmm10
	vunpckhpd %xmm11, %xmm11, %xmm3
	vaddsd	%xmm3, %xmm11, %xmm11
	testq	%rax, %rax
	jz	.Lpanel_store

.Lpanel_scalar:
	vmovsd	(%r9,%rbx), %xmm3
	vmulsd	8(%rdi,%rbx), %xmm3, %xmm12
	vaddsd	%xmm12, %xmm8, %xmm8
	vmulsd	8(%r13,%rbx), %xmm3, %xmm12
	vaddsd	%xmm12, %xmm9, %xmm9
	vmulsd	8(%r14,%rbx), %xmm3, %xmm12
	vaddsd	%xmm12, %xmm10, %xmm10
	vmulsd	8(%r15,%rbx), %xmm3, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	addq	$8, %rbx
	decq	%rax
	jnz	.Lpanel_scalar

.Lpanel_store:
	vmulsd	%xmm0, %xmm8, %xmm8
	vmovsd	%xmm8, (%rdi)
	vmulsd	%xmm0, %xmm9, %xmm9
	vmovsd	%xmm9, (%r13)
	vmulsd	%xmm0, %xmm10, %xmm10
	vmovsd	%xmm10, (%r14)
	vmulsd	%xmm0, %xmm11, %xmm11
	vmovsd	%xmm11, (%r15)
	addq	$8, %rdi		# next row i+1
	addq	$8, %r13
	addq	$8, %r14
	addq	$8, %r15
	leaq	1(%rcx), %rax
	leaq	(%r9,%rax,8), %r9	# next L column: += (dim+1)*8
	decq	%r11
	jnz	.Lpanel_row

	subq	%rsi, %rdi		# rewind the dim rows walked (dim*8 bytes)
	leaq	(%rdi,%rsi,4), %rdi	# step over 4 columns (4*dim*8 bytes)
	subq	$4, %r12
	cmpq	$4, %r12
	jae	.Lpanel

# ---------------------- remaining columns (1 at a time) ----------------------
.Lsingle_setup:
	testq	%r12, %r12
	jz	.Ldone

.Lsingle_col:
	movq	%rdi, %r8		# r8 = &x[i] of this column
	leaq	8(%rdx), %r9
	movq	%rcx, %r11

.Lsingle_row:
	vmovsd	(%r8), %xmm8		# acc = x_i (upper lanes zeroed)
	xorl	%ebx, %ebx
	leaq	-1(%r11), %rax		# dot product length
	cmpq	$4, %rax
	jb	.Lsingle_reduce

.Lsingle_vec:
	vmovupd	(%r9,%rbx), %ymm3
	vmulpd	8(%r8,%rbx), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8
	addq	$32, %rbx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lsingle_vec

.Lsingle_reduce:
	vextractf128 $1, %ymm8, %xmm3
	vaddpd	%xmm3, %xmm8, %xmm8
	vunpckhpd %xmm8, %xmm8, %xmm3
	vaddsd	%xmm3, %xmm8, %xmm8
	testq	%rax, %rax
	jz	.Lsingle_store

.Lsingle_scalar:
	vmovsd	(%r9,%rbx), %xmm3
	vmulsd	8(%r8,%rbx), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm8, %xmm8
	addq	$8, %rbx
	decq	%rax
	jnz	.Lsingle_scalar

.Lsingle_store:
	vmulsd	%xmm0, %xmm8, %xmm8
	vmovsd	%xmm8, (%r8)
	addq	$8, %r8
	leaq	1(%rcx), %rax
	leaq	(%r9,%rax,8), %r9	# += (dim+1)*8
	decq	%r11
	jnz	.Lsingle_row

	addq	%rsi, %rdi		# next column (+= dim*8 bytes)
	decq	%r12
	jnz	.Lsingle_col

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	tri_left_apply, .-tri_left_apply

	.section .note.GNU-stack,"",@progbits
