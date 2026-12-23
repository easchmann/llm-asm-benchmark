	.text
	.globl	spmv

# void spmv(
#   long nrows,        // rdi
#   long ncols,        // rsi
#   const long *rowptr,// rdx
#   const long *col,   // rcx
#   const double *val, // r8
#   const double *x,   // r9
#   double *y          // 8(%rsp)
# )
spmv:
	push	%rbp
	mov	%rsp, %rbp
	push	%r12
	push	%r13
	push	%r14

	# Load y pointer from stack
	mov	16(%rbp), %r10	# y

	# Loop over rows
	xor	%r11, %r11	# i = 0
.Lrow_loop:
	cmp	%rdi, %r11
	jge	.Ldone

	# Initialize accumulator to 0.0
	xorpd	%xmm0, %xmm0		# s = 0.0

	# Get row boundaries: k = rowptr[i], end = rowptr[i+1]
	mov	(%rdx, %r11, 8), %r12	# k = rowptr[i]
	mov	8(%rdx, %r11, 8), %r13	# end = rowptr[i+1]

	# Inner loop
.Lcol_loop:
	cmp	%r13, %r12
	jge	.Lstore

	# Load col index
	mov	(%rcx, %r12, 8), %r14	# col[k]
	# Load x[col[k]]
	movsd	(%r9, %r14, 8), %xmm1
	# Load val[k]
	mulsd	(%r8, %r12, 8), %xmm1
	addsd	%xmm1, %xmm0

	inc	%r12
	jmp	.Lcol_loop

.Lstore:
	# y[i] = s
	movsd	%xmm0, (%r10, %r11, 8)

	inc	%r11
	jmp	.Lrow_loop

.Ldone:
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	ret
