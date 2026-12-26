	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Arguments (System V AMD64 ABI):
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# [rsp+8] = y

	# Prologue
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Save arguments to callee-saved registers
	movq    %rdi, %r12          # r12 = nrows
	movq    %rdx, %r14          # r14 = rowptr
	movq    %rcx, %r15          # r15 = col
	movq    %r8,  %rbx          # rbx = val
	movq    %r9,  %r13          # r13 = x
	movq    16(%rbp), %rcx      # rcx = y

	# Loop variables:
	# %r10 = i (row index)
	# %r11 = k (current nonzero index)
	# %r14 = rowptr (callee-saved)
	# %r15 = col (callee-saved)
	# %rbx = val (callee-saved)
	# %r13 = x (callee-saved)
	# We need another register for k_end. Let's use %r14 temporarily? No, r14 is rowptr.
	# Let's use %rax for k_end since it's caller-saved.

	xorl    %r10d, %r10d        # r10 = i = 0

.Lrow_loop:
	cmpq    %r12, %r10
	jge     .Ldone               # if i >= nrows, done

	# s = 0.0
	movsd   .LC0(%rip), %xmm0

	# k_start = rowptr[i]
	movq    (%r14,%r10,8), %r11   # r11 = rowptr[i] = k_start

	# k_end = rowptr[i+1]
	movq    8(%r14,%r10,8), %rax  # rax = rowptr[i+1] = k_end

.Lcol_loop:
	cmpq    %rax, %r11
	jge     .Lstore_row           # if k >= k_end, store y[i]

	# col_idx = col[k]
	movq    (%r15,%r11,8), %r14   # r14 = col[k] (temporarily, r14 is rowptr but we don't need it here)

	# x_val = x[col_idx]
	movsd   (%r13,%r14,8), %xmm1  # xmm1 = x[col[k]]

	# val_k = val[k]
	mulsd   (%rbx,%r11,8), %xmm1  # xmm1 = val[k] * x[col[k]]

	# s += val_k
	addsd   %xmm1, %xmm0

	# k++
	addq    $1, %r11
	jmp     .Lcol_loop

.Lstore_row:
	# y[i] = s
	movsd   %xmm0, (%rcx,%r10,8)

	# i++
	addq    $1, %r10
	jmp     .Lrow_loop

.Ldone:
	# Epilogue
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size spmv, .-spmv

	.section .rodata
.LC0:
	.zero 8
	.section .note.GNU-stack,"",@progbits
