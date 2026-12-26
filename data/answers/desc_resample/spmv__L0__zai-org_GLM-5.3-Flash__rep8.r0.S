# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y[i] = sum_k val[k]*x[col[k]] for
# k in [rowptr[i], rowptr[i+1]). GNU assembler, AT&T syntax, System V ABI.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Arguments (System V):
	#   rdi = nrows    rsi = ncols      rdx = rowptr
	#   rcx = col      r8  = val        r9  = x
	#   [rbp+16] = y   (first stack argument)

	mov	16(%rbp), %r11		# r11 = y
	mov	%rdi, %r14		# r14 = nrows
	xor	%edi, %edi		# rdi = i = 0 (row loop counter)

.Lrow_loop:
	# r10 = k = rowptr[i], rbx = rowptr[i+1]
	mov	(%rdx,%rdi,8), %r10
	mov	8(%rdx,%rdi,8), %rbx

	# zero the vector accumulator (ymm4) and the scalar tail accumulator (xmm5)
	vxorps	%xmm4, %xmm4, %xmm4
	vxorps	%xmm5, %xmm5, %xmm5

	cmp	%rbx, %r10		# empty row?
	je	.Lstore

.Lchunk:
	# while (kend - k >= 4) process 4 nonzeros at a time
	mov	%rbx, %rax
	sub	%r10, %rax
	cmp	$4, %rax
	jb	.Ltail

	# load 4 values into ymm0
	vmovupd	(%r8,%r10,8), %xmm0
	vmovupd	16(%r8,%r10,8), %xmm1
	vinsertf128 $1, %xmm1, %ymm0, %ymm0

	# gather x[col[k..k+3]] into ymm2 using 64-bit column indices
	mov	(%rcx,%r10,8), %r12
	mov	8(%rcx,%r10,8), %r13
	vmovsd	(%r9,%r12,8), %xmm2
	vmovhpd	(%r9,%r13,8), %xmm2, %xmm2
	mov	16(%rcx,%r10,8), %r12
	mov	24(%rcx,%r10,8), %r13
	vmovsd	(%r9,%r12,8), %xmm3
	vmovhpd	(%r9,%r13,8), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2

	# acc += val * xval (all 4 lanes)
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	add	$4, %r10
	jmp	.Lchunk

.Ltail:
	# scalar remainder loop (0..3 elements)
	cmp	%rbx, %r10
	jae	.Lstore
	mov	(%rcx,%r10,8), %r12	# c = col[k]
	vmovsd	(%r9,%r12,8), %xmm0	# x[c]
	vmulsd	(%r8,%r10,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	inc	%r10
	jmp	.Ltail

.Lstore:
	# horizontal sum of ymm4: [a0 a1 a2 a3] -> full sum in low lane of xmm0
	vextractf128 $1, %ymm4, %xmm0
	vaddpd	%xmm4, %xmm0, %xmm0	# [a0+a2, a1+a3]
	vhaddpd	%xmm0, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# [total, total]
	vaddsd	%xmm5, %xmm0, %xmm0	# add scalar tail contributions
	vmovsd	%xmm0, (%r11,%rdi,8)	# y[i] = s

	inc	%rdi
	cmp	%r14, %rdi
	jb	.Lrow_loop

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
