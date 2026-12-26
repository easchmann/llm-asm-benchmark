	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Read y pointer from stack before any pushes
	# At function entry, [rsp] = return address, [rsp+8] = y
	movq	8(%rsp), %rax	# rax = y (temporarily)
	
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Arguments (System V AMD64 ABI):
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr (const long *)
	# rcx = col (const long *)
	# r8  = val (const double *)
	# r9  = x (const double *)
	# rax = y (const double *) - saved above
	
	movq	%rdi, %r13	# r13 = nrows
	movq	%rdx, %r14	# r14 = rowptr
	movq	%rcx, %r15	# r15 = col
	movq	%r8, %r10	# r10 = val
	movq	%r9, %r11	# r11 = x
	movq	%rax, %r12	# r12 = y
	
	# Check if nrows <= 0
	cmpq	$0, %r13
	jle	.Lend
	
	xorq	%rbx, %rbx	# rbx = i (row counter)
	
.Lrow_loop:
	cmpq	%rbx, %r13
	jl	.Lend
	
	# Load rowptr[i] and rowptr[i+1]
	movq	(%r14, %rbx, 8), %rax	# rax = rowptr[i]
	movq	8(%r14, %rbx, 8), %rcx	# rcx = rowptr[i+1]
	
	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0	# xmm0 = 0.0 (double)
	
	# Check if row is empty
	cmpq	%rax, %rcx
	jle	.Lrow_done
	
	# Process nonzeros in the row
	# k starts at rowptr[i] (in rax)
	movq	%rax, %rdx	# rdx = k
	
.Linner_loop:
	cmpq	%rcx, %rdx
	jge	.Lrow_done
	
	# col[k]
	movq	(%r15, %rdx, 8), %rax	# rax = col[k]
	
	# val[k]
	movsd	(%r10, %rdx, 8), %xmm1	# xmm1 = val[k]
	
	# x[col[k]]
	movsd	(%r11, %rax, 8), %xmm2	# xmm2 = x[col[k]]
	
	# s += val[k] * x[col[k]]
	mulsd	%xmm2, %xmm1	# xmm1 = val[k] * x[col[k]]
	addsd	%xmm1, %xmm0	# xmm0 += xmm1
	
	incq	%rdx
	jmp	.Linner_loop
	
.Lrow_done:
	# y[i] = s (in xmm0)
	movsd	%xmm0, (%r12, %rbx, 8)
	
	incq	%rbx
	jmp	.Lrow_loop
	
.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spmv, .-spmv
