	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows,          %rdi
#           long ncols,          %rsi   (unused)
#           const long *rowptr,  %rdx
#           const long *col,     %rcx
#           const double *val,   %r8
#           const double *x,     %r9
#           double *y)           8(%rsp) at entry
spmv:
	push	%rbx
	push	%r12
	push	%r13
	mov	32(%rsp), %r10		# y  (8 + 3*8 pushes)

	xor	%r11d, %r11d		# i = 0
	test	%rdi, %rdi
	jle	.Ldone

.Lrow:
	mov	(%rdx,%r11,8), %rax	# k   = rowptr[i]
	mov	8(%rdx,%r11,8), %rbx	# end = rowptr[i+1]

	vxorpd	%xmm0, %xmm0, %xmm0	# scalar accumulator
	vxorpd	%xmm1, %xmm1, %xmm1	# vector acc 0 (zeroes full ymm1)
	vxorpd	%xmm5, %xmm5, %xmm5	# vector acc 1 (zeroes full ymm5)

	mov	%rbx, %r12
	sub	%rax, %r12		# nnz in this row
	jle	.Lstore			# empty row -> y[i] = 0

	cmp	$8, %r12
	jl	.Lrem4
	mov	%r12, %r13
	shr	$3, %r13		# number of 8-element blocks

	.p2align 4
.L8:
	# ---- first group of 4 ----
	vmovdqu	(%rcx,%rax,8), %ymm2		# 4 column indices (64-bit)
	vpcmpeqd %ymm3, %ymm3, %ymm3		# gather mask = all ones
	vxorpd	%xmm4, %xmm4, %xmm4
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4	# ymm4 = x[col[k..k+3]]
	vmulpd	(%r8,%rax,8), %ymm4, %ymm4	# * val[k..k+3]
	vaddpd	%ymm4, %ymm1, %ymm1
	# ---- second group of 4 ----
	vmovdqu	32(%rcx,%rax,8), %ymm2
	vpcmpeqd %ymm3, %ymm3, %ymm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4
	vmulpd	32(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5

	add	$8, %rax
	dec	%r13
	jnz	.L8

.Lrem4:
	mov	%rbx, %r12
	sub	%rax, %r12
	cmp	$4, %r12
	jl	.Lhsum

	vmovdqu	(%rcx,%rax,8), %ymm2
	vpcmpeqd %ymm3, %ymm3, %ymm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4
	vmulpd	(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	add	$4, %rax

.Lhsum:
	vaddpd	%ymm5, %ymm1, %ymm1
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm0

	.p2align 4
.Lscal:
	cmp	%rbx, %rax
	jge	.Lstore
	mov	(%rcx,%rax,8), %r12		# j = col[k]
	vmovsd	(%r9,%r12,8), %xmm2		# x[j]
	vmulsd	(%r8,%rax,8), %xmm2, %xmm2	# * val[k]
	vaddsd	%xmm2, %xmm0, %xmm0
	inc	%rax
	jmp	.Lscal

.Lstore:
	vmovsd	%xmm0, (%r10,%r11,8)		# y[i]
	inc	%r11
	cmp	%rdi, %r11
	jl	.Lrow

.Ldone:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
