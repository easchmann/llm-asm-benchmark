	.text
	.globl spmv
	.type spmv, @function

spmv:
	# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
	#
	# System V x86-64 calling convention:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rsp+8] = y
	#
	# Callee-saved registers we use: rbx, r12, r13, r14, r15
	# We also need to save rbp if we use it, or just avoid using it.

	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Save arguments to callee-saved registers
	movq    %rdi, %r15       # nrows
	movq    %rsi, %r14       # ncols (not really needed but saving)
	movq    %rdx, %r12       # rowptr
	movq    %rcx, %rbx       # col
	# r8 = val, r9 = x, keep as is
	# y is at [rbp+8] (original rsp + 8)
	movq    8(%rbp), %r13    # y pointer

	# Loop over rows
	movq    $0, %rax         # i = 0 (row index)
	cmpq    %r15, %rax
	jge     .spmv_done       # if nrows <= 0, done (but nrows >= 1 per spec)

.spmv_row_loop:
	# rax = i
	movq    (%r12,%rax,8), %rcx       # rowptr[i]
	movq    8(%r12,%rax,8), %rdx      # rowptr[i+1]

	# Load y[i] into xmm0
	movsd   (%r13,%rax,8), %xmm0

	# Loop over nonzeros from rcx to rdx-1
	cmpq    %rdx, %rcx
	jge     .spmv_row_done

.spmv_nz_loop:
	# Load col[k]
	movq    (%rbx,%rcx,8), %rsi       # col[k]
	# Load x[col[k]]
	movsd   (%r9,%rsi,8), %xmm1
	# Multiply by val[k]
	mulsd   (%r8,%rcx,8), %xmm1
	# Add to accumulator
	addsd   %xmm1, %xmm0

	incl    %rcx
	cmpq    %rdx, %rcx
	jl      .spmv_nz_loop

.spmv_row_done:
	# Store y[i]
	movsd   %xmm0, (%r13,%rax,8)

	incl    %rax
	cmpq    %r15, %rax
	jl      .spmv_row_loop

.spmv_done:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size spmv, .-spmv
