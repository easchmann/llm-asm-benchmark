# void blend_product(double *P, const double *U, double s, const double *V,
#                    long rows, double t, long cols, long inner)
#
#   P <- s * U * V + t * P
#
# System V AMD64:
#   rdi = P   rsi = U   xmm0 = s   rdx = V
#   rcx = rows   xmm1 = t   r8 = cols   r9 = inner
#
# Column-major layout:  A(i,j) is at A + (j*rows + i)*8 bytes.
# The summation over the inner dimension is performed strictly in increasing
# k order (exactly as in the naive triple loop), so each output element is
# built up lane-wise in reference order.
#
# Fix over the previous version: the scalar tail now reloads `cols` for every
# leftover row; previously the column loop destroyed the counter and, with
# rows % 4 >= 2, the second leftover row looped off the end of the arrays.
	.file	"blend_product.S"
	.text
	.p2align 4
	.globl	blend_product
	.type	blend_product, @function

blend_product:
	# ---- callee saved registers -------------------------------------
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp			# scratch slot (holds cols)

	# ---- constants --------------------------------------------------
	vbroadcastsd	%xmm0, %ymm14		# ymm14 = [s s s s]
	vbroadcastsd	%xmm1, %ymm15		# ymm15 = [t t t t]

	lea	(,%rcx,8), %r15		# r15 = rows*8  (column stride of U and P)
	mov	%rcx, %r12
	and	$-4, %r12			# rows & ~3
	lea	(,%r12,8), %r12		# r12 = (rows & ~3)*8  (row-loop byte limit)
	lea	(,%r9,8), %r11		# r11 = inner*8 (column stride of V)

	mov	%rdi, %rbp		# rbp = P base
	mov	%rsi, %r13		# r13 = U base
	mov	%rdx, %r10		# r10 = V base
	mov	%r8, (%rsp)		# save cols for the scalar part

	test	%r12, %r12
	jz	.Lscalar_rows		# rows < 4 : only scalar work is needed

	mov	%rbp, %rbx		# rbx = running P column base
	mov	%r10, %r14		# r14 = running V column base

# ======================================================================
# decide how to process the next columns
# ======================================================================
.Ldispatch:
	cmp	$4, %r8
	jb	.Lcol_single

	# --------------------------------------------------------------
	# block of 4 columns, rows processed in groups of 4 (AVX2)
	# --------------------------------------------------------------
	xor	%edi, %edi			# byte offset of the 4-row group
.Lrow4:
	vxorpd	%ymm0, %ymm0, %ymm0		# acc for column j0
	vxorpd	%ymm1, %ymm1, %ymm1		# acc for column j0+1
	vxorpd	%ymm2, %ymm2, %ymm2		# acc for column j0+2
	vxorpd	%ymm3, %ymm3, %ymm3		# acc for column j0+3

	lea	(%r13,%rdi), %rax		# U[i..i+3, k]
	mov	%r14, %rsi			# V[k, j0]
	lea	(%r14,%r11,2), %rdx		# V[k, j0+2]
	mov	%r9, %rcx			# k counter

.Lk4:
	vmovupd	(%rax), %ymm8			# U[i..i+3, k]
	vbroadcastsd	(%rsi), %ymm9		# V[k, j0]
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vbroadcastsd	(%rsi,%r11), %ymm9	# V[k, j0+1]
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vbroadcastsd	(%rdx), %ymm9		# V[k, j0+2]
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vbroadcastsd	(%rdx,%r11), %ymm9	# V[k, j0+3]
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3
	add	%r15, %rax			# next k in U
	add	$8, %rsi
	add	$8, %rdx
	dec	%rcx
	jz	.Lk4_done

	vmovupd	(%rax), %ymm8			# second k of the unrolled pair
	vbroadcastsd	(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vbroadcastsd	(%rsi,%r11), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vbroadcastsd	(%rdx), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vbroadcastsd	(%rdx,%r11), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3
	add	%r15, %rax
	add	$8, %rsi
	add	$8, %rdx
	dec	%rcx
	jnz	.Lk4
.Lk4_done:

	# P = s*acc + t*P   for the four columns
	lea	(%rbx,%rdi), %rax		# P[i..i+3, j0]
	vmovupd	(%rax), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8		# t*P
	vmulpd	%ymm14, %ymm0, %ymm0		# s*acc
	vaddpd	%ymm8, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)

	lea	(%rax,%r15), %rax		# column j0+1
	vmovupd	(%rax), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8
	vmulpd	%ymm14, %ymm1, %ymm1
	vaddpd	%ymm8, %ymm1, %ymm1
	vmovupd	%ymm1, (%rax)

	lea	(%rax,%r15), %rax		# column j0+2
	vmovupd	(%rax), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8
	vmulpd	%ymm14, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)

	lea	(%rax,%r15), %rax		# column j0+3
	vmovupd	(%rax), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8
	vmulpd	%ymm14, %ymm3, %ymm3
	vaddpd	%ymm8, %ymm3, %ymm3
	vmovupd	%ymm3, (%rax)

	add	$32, %rdi			# next group of 4 rows
	cmp	%r12, %rdi
	jb	.Lrow4

	lea	(%rbx,%r15,4), %rbx		# P base of the next 4 columns
	lea	(%r14,%r11,4), %r14		# V base of the next 4 columns
	sub	$4, %r8
	jmp	.Ldispatch

	# --------------------------------------------------------------
	# remaining columns (1 .. 3), one at a time
	# --------------------------------------------------------------
.Lcol_single:
	test	%r8, %r8
	jz	.Lscalar_rows

	xor	%edi, %edi
.Lrow1:
	vxorpd	%ymm0, %ymm0, %ymm0		# acc for the current column
	lea	(%r13,%rdi), %rax		# U[i..i+3, k]
	mov	%r14, %rsi			# V[k, j]
	mov	%r9, %rcx
.Lk1:
	vbroadcastsd	(%rsi), %ymm8		# V[k, j]
	vmovupd	(%rax), %ymm9			# U[i..i+3, k]
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	add	%r15, %rax
	add	$8, %rsi
	dec	%rcx
	jnz	.Lk1

	lea	(%rbx,%rdi), %rax		# P[i..i+3, j]
	vmovupd	(%rax), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8		# t*P
	vmulpd	%ymm14, %ymm0, %ymm0		# s*acc
	vaddpd	%ymm8, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)

	add	$32, %rdi
	cmp	%r12, %rdi
	jb	.Lrow1

	add	%r15, %rbx			# next P column
	add	%r11, %r14			# next V column
	dec	%r8
	jmp	.Lcol_single

	# ==================================================================
	# rows & 3  leftover rows: simple scalar code, all columns
	# ==================================================================
.Lscalar_rows:
	mov	%r12, %rdi			# byte offset of the first leftover row
.Lsrow:
	cmp	%r15, %rdi
	jae	.Ldone

	mov	(%rsp), %r8			# reload cols for this row (FIX)
	mov	%rbp, %rsi
	add	%rdi, %rsi			# P[row, 0]
	mov	%r10, %rdx			# &V[0, 0]

.Lscol:
	vxorpd	%xmm0, %xmm0, %xmm0		# acc
	lea	(%r13,%rdi), %rax		# &U[row, 0]
	mov	%r9, %rcx
.Lsk:
	vmovsd	(%rax), %xmm8			# U[row, k]
	vmulsd	(%rdx), %xmm8, %xmm8		# U[row,k]*V[k, j]
	vaddsd	%xmm8, %xmm0, %xmm0
	add	%r15, %rax			# next k in U
	add	$8, %rdx			# next k in V (ends past the column)
	dec	%rcx
	jnz	.Lsk

	vmulsd	%xmm14, %xmm0, %xmm0		# s*acc
	vmovsd	(%rsi), %xmm8			# P[row, j]
	vmulsd	%xmm15, %xmm8, %xmm8		# t*P
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	add	%r15, %rsi			# next P column
	dec	%r8
	jnz	.Lscol            # rdx already points at the next V column

	add	$8, %rdi			# next leftover row
	jmp	.Lsrow

.Ldone:
	vzeroupper
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	blend_product, .-blend_product
	.section	.note.GNU-stack,"",@progbits
