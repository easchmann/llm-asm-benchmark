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
	# [rsp+8]  = y

	# Prologue
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rdi, %r12          # r12 = nrows
	movq    %rsi, %r13          # r13 = ncols (not really needed except bounds, skip)
	movq    %rdx, %r14          # r14 = rowptr
	movq    %rcx, %r15          # r15 = col
	movq    %r8,  %rax          # rax = val
	movq    %r9,  %rbx          # rbx = x
	movq    8(%rbp), %rcx       # rcx = y

	# We'll use registers:
	# %r12 = nrows
	# %r14 = rowptr
	# %r15 = col
	# %rax = val
	# %rbx = x
	# %rcx = y
	# Loop variables in %r10, %r11 etc.

	# Set up zero vector
	# We'll use XMM0 for accumulator

	# i = 0
	xorl    %r10d, %r10d        # r10 = i

.Lrow_loop:
	cmpl    %r10d, %r12d
	jae     .Ldone               # if i >= nrows, done

	# s = 0.0
	movsd   .LC0(%rip), %xmm0

	# k_start = rowptr[i]
	movslq  (%r14,%r10,8), %r11   # r11 = rowptr[i]  (load as long)
	# Actually rowptr[i] is a long, so:
	movq    (%r14,%r10,8), %r11   # r11 = rowptr[i]

	# k_end = rowptr[i+1]
	movq    8(%r14,%r10,8), %r13  # r13 = rowptr[i+1]

	# k = r11
	movq    %r11, %r14             # Wait, r14 is rowptr. Let me use different regs.

	# Let me re-think register allocation:
	# %r12 = nrows
	# %r14 = rowptr (pointer)
	# %r15 = col (pointer)
	# %rax = val (pointer)
	# %rbx = x (pointer)
	# %rcx = y (pointer)
	# %r10 = i
	# %r11 = k (current)
	# %r13 = k_end

	# Redo:
	movq    (%r14,%r10,8), %r11   # r11 = rowptr[i]
	movq    8(%r14,%r10,8), %r13  # r13 = rowptr[i+1]

	# s = 0
	movsd   .LC0(%rip), %xmm0

.Lcol_loop:
	cmpq    %r13, %r11
	jae     .Lstore_row           # if k >= k_end, store y[i]

	# col_idx = col[k]
	movq    (%r15,%r11,8), %r14   # r14 = col[k]

	# x_val = x[col_idx]
	movsd   (%rbx,%r14,8), %xmm1  # xmm1 = x[col[k]]

	# val_k = val[k]
	mulsd   (%rax,%r11,8), %xmm1  # xmm1 = val[k] * x[col[k]]

	# s += val_k
	addsd   %xmm1, %xmm0

	# k++
	incq    %r11
	jmp     .Lcol_loop

.Lstore_row:
	# y[i] = s
	movsd   %xmm0, (%rcx,%r10,8)

	# i++
	incq    %r10
	jmp     .Lrow_loop

.Ldone:
	# Epilogue
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popq    %rbp
	ret

	.size spmv, .-spmv

	.section .rodata
.LC0:
	.zero 8
	.section .note.GNU-stack,"",@progbits
