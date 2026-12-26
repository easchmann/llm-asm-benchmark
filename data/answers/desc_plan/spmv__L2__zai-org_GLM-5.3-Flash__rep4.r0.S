# spmv: y = M x, M given in CSR format by rowptr/col/val.
# GNU assembler, AT&T syntax, System V ABI, x86-64 Linux.
# Uses AVX (VEX-encoded 128-bit) only; no AVX-512.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp
	mov	%rsp, %rbp
	# 0(%rbp) = saved rbp, 8(%rbp) = return address, 16(%rbp) = y (7th arg)

	# Register roles:
	#   rdi = row counter (nrows, decremented per row)
	#   rbx = rowptr current position (advanced 8 bytes/row)
	#   r12 = y current position (advanced 8 bytes/row)
	#   r13 = col base pointer
	#   r14 = val base pointer
	#   r15 = x base pointer
	#   rax = remaining nonzero count for current row (scratch)
	#   rcx = current nonzero element subscript j (index into col/val)
	#   rdx = scratch
	#   r10 / r11 = column-index scratch
	#   xmm0 = pair accumulator [sum_lo, sum_hi], xmm2-xmm4 = scratch

	mov	%rdx, %rbx		# rowptr
	mov	%rcx, %r13		# col
	mov	%r8,  %r14		# val
	mov	%r9,  %r15		# x
	mov	16(%rbp), %r12		# y

.Lrow_loop:
	mov	(%rbx), %rcx		# j = rowptr[i]        (element index)
	mov	8(%rbx), %rax		# e = rowptr[i+1]
	sub	%rcx, %rax		# nnz = e - j
	vxorpd	%xmm0, %xmm0, %xmm0	# zero pair accumulator (no false deps)

.Lpair_loop:
	cmp	$2, %rax
	jb	.Ltail

	# Process nonzeros j and j+1 as a pair.
	vmovupd	(%r14,%rcx,8), %xmm3	# xmm3 = [val[j], val[j+1]]
	mov	(%r13,%rcx,8), %r10	# col[j]
	mov	8(%r13,%rcx,8), %r11	# col[j+1]
	vmovsd	(%r15,%r10,8), %xmm2	# xmm2 = x[col[j]]
	vmovsd	(%r15,%r11,8), %xmm4	# xmm4 = x[col[j+1]]
	vunpcklpd %xmm2, %xmm4, %xmm4	# xmm4 = [x[col[j]], x[col[j+1]]]
	vmulpd	%xmm4, %xmm3, %xmm3	# xmm3 = [val[j]*x[col[j]], val[j+1]*x[col[j+1]]]
	vaddpd	%xmm3, %xmm0, %xmm0	# accumulate into pair accumulator

	add	$2, %rcx		# j += 2
	sub	$2, %rax		# nnz -= 2
	jmp	.Lpair_loop

.Ltail:
	test	%rax, %rax
	je	.Lstore

	# One leftover nonzero: scalar tail.
	vmovsd	(%r14,%rcx,8), %xmm3	# val[j]
	mov	(%r13,%rcx,8), %r10	# col[j]
	vmovsd	(%r15,%r10,8), %xmm2	# x[col[j]]
	vmulsd	%xmm2, %xmm3, %xmm3	# val[j]*x[col[j]]
	vaddsd	%xmm3, %xmm0, %xmm0	# add into low lane of accumulator

.Lstore:
	vpermilpd $1, %xmm0, %xmm1	# xmm1 low = high lane of accumulator
	vaddsd	%xmm1, %xmm0, %xmm0	# total sum in low lane (0 + 0 for empty rows)
	vmovsd	%xmm0, (%r12)		# y[i] = row sum

	add	$8, %rbx		# next rowptr entry
	add	$8, %r12		# next y element
	dec	%rdi
	jnz	.Lrow_loop

	mov	%rbp, %rsp
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	spmv, .-spmv
