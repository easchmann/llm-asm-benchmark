	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# System V AMD64:
#   rdi = n    rsi = x1    rdx = x2    rcx = y_1    r8 = y_2    r9 = A
#
# Register use:
#   rbx = 8*n (row stride, bytes)      r11 = 8*(n & ~3) (vector bound)
#   rbp = A base (pristine copy)       r9  = running row-0 pointer
#   r12/r13/r14 = row 1/2/3 pointers   r10 = inner byte index
#   rax = outer loop counter
#   r15 = running x1 pointer (phase 1) / running y_2 pointer (phase 2)

# Per-row epilogue for one phase-1 row of a 4-row block:
#   horizontally reduce ymm<num>, handle the scalar tail (j = n&~3 .. n-1),
#   fold in the initial x1 value and store it back.
.macro P1ROW	num, row, xoff
	vextractf128	$1, %ymm\num, %xmm4
	vaddpd	%xmm4, %xmm\num, %xmm\num
	vunpckhpd	%xmm\num, %xmm\num, %xmm4
	vaddsd	%xmm4, %xmm\num, %xmm\num
	movq	%r11, %r10
9900:
	cmpq	%rbx, %r10
	jae	9901f
	vmovsd	(\row,%r10), %xmm5
	vmulsd	(%rcx,%r10), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm\num, %xmm\num
	addq	$8, %r10
	jmp	9900b
9901:
	vaddsd	\xoff(%r15), %xmm\num, %xmm\num
	vmovsd	%xmm\num, \xoff(%r15)
.endm

mvt:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rdi,8), %rbx		# rbx = 8*n
	movq	%rbx, %r11
	andq	$-32, %r11		# r11 = 8*(n & ~3)
	movq	%r9, %rbp		# rbp = A base
	movq	%rsi, %r15		# r15 = running x1 pointer

# ============ Phase 1: x1[i] += sum_j A[i][j] * y_1[j] ============
	movq	%rdi, %rax
	shrq	$2, %rax		# rax = n/4 full row blocks
	testq	%rax, %rax
	je	.Lp1_rem_init

.Lp1_blk:
	leaq	(%r9,%rbx), %r12	# &A[i+1][0]
	leaq	(%r12,%rbx), %r13	# &A[i+2][0]
	leaq	(%r13,%rbx), %r14	# &A[i+3][0]

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%r10d, %r10d
.Lp1_blk_vec:
	cmpq	%r11, %r10
	jae	.Lp1_blk_vec_done
	vmovupd	(%rcx,%r10), %ymm4	# y_1[j..j+3]
	vmulpd	(%r9,%r10), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	(%r12,%r10), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	(%r13,%r10), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%r14,%r10), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$32, %r10
	jmp	.Lp1_blk_vec
.Lp1_blk_vec_done:

	P1ROW	0, %r9,  0
	P1ROW	1, %r12, 8
	P1ROW	2, %r13, 16
	P1ROW	3, %r14, 24

	leaq	(%r9,%rbx,4), %r9	# advance 4 rows (32*n bytes)
	addq	$32, %r15		# advance 4 x1 elements
	subq	$1, %rax
	jne	.Lp1_blk

.Lp1_rem_init:
	movq	%rdi, %rax
	andq	$3, %rax		# rax = n % 4 leftover rows
	testq	%rax, %rax
	je	.Lp2_init

.Lp1_rem:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d
.Lp1_rem_vec:
	cmpq	%r11, %r10
	jae	.Lp1_rem_vec_done
	vmovupd	(%rcx,%r10), %ymm1
	vmulpd	(%r9,%r10), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r10
	jmp	.Lp1_rem_vec
.Lp1_rem_vec_done:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	# r10 == r11 here: scalar tail j = (n&~3) .. n-1
.Lp1_rem_tail:
	cmpq	%rbx, %r10
	jae	.Lp1_rem_tail_done
	vmovsd	(%r9,%r10), %xmm1
	vmulsd	(%rcx,%r10), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r10
	jmp	.Lp1_rem_tail
.Lp1_rem_tail_done:
	vaddsd	(%r15), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)
	addq	%rbx, %r9
	addq	$8, %r15
	subq	$1, %rax
	jne	.Lp1_rem

# ============ Phase 2: x2[i] += sum_j A[j][i] * y_2[j] ============
# Row-wise formulation: for each row j, x2[i] += A[j][i] * y_2[j].
# Fully contiguous accesses; contributions in increasing j order.
.Lp2_init:
	movq	%rbp, %r9		# restart at row 0 of A
	movq	%r8, %r15		# r15 = running y_2 pointer

	movq	%rdi, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	je	.Lp2_rem_init

.Lp2_blk:
	leaq	(%r9,%rbx), %r12
	leaq	(%r12,%rbx), %r13
	leaq	(%r13,%rbx), %r14

	vbroadcastsd	(%r15), %ymm4	# y_2[j]
	vbroadcastsd	8(%r15), %ymm5	# y_2[j+1]
	vbroadcastsd	16(%r15), %ymm6	# y_2[j+2]
	vbroadcastsd	24(%r15), %ymm7	# y_2[j+3]

	xorl	%r10d, %r10d
.Lp2_blk_vec:
	cmpq	%r11, %r10
	jae	.Lp2_blk_tail
	vmovupd	(%rdx,%r10), %ymm0	# x2[i..i+3]
	vmulpd	(%r9,%r10), %ymm4, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	(%r12,%r10), %ymm5, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	(%r13,%r10), %ymm6, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	(%r14,%r10), %ymm7, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r10)
	addq	$32, %r10
	jmp	.Lp2_blk_vec

.Lp2_blk_tail:				# scalar tail i = (n&~3) .. n-1
	cmpq	%rbx, %r10
	jae	.Lp2_blk_next
	vmovsd	(%rdx,%r10), %xmm0
	vmulsd	(%r9,%r10), %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	(%r12,%r10), %xmm5, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	(%r13,%r10), %xmm6, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	(%r14,%r10), %xmm7, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r10)
	addq	$8, %r10
	jmp	.Lp2_blk_tail
.Lp2_blk_next:
	leaq	(%r9,%rbx,4), %r9	# advance 4 rows
	addq	$32, %r15		# advance 4 y_2 elements
	subq	$1, %rax
	jne	.Lp2_blk

.Lp2_rem_init:
	movq	%rdi, %rax
	andq	$3, %rax
	testq	%rax, %rax
	je	.Ldone

.Lp2_rem:
	vbroadcastsd	(%r15), %ymm4
	xorl	%r10d, %r10d
.Lp2_rem_vec:
	cmpq	%r11, %r10
	jae	.Lp2_rem_tail
	vmovupd	(%rdx,%r10), %ymm0
	vmulpd	(%r9,%r10), %ymm4, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r10)
	addq	$32, %r10
	jmp	.Lp2_rem_vec
.Lp2_rem_tail:
	cmpq	%rbx, %r10
	jae	.Lp2_rem_next
	vmovsd	(%rdx,%r10), %xmm0
	vmulsd	(%r9,%r10), %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r10)
	addq	$8, %r10
	jmp	.Lp2_rem_tail
.Lp2_rem_next:
	addq	%rbx, %r9
	addq	$8, %r15
	subq	$1, %rax
	jne	.Lp2_rem

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
