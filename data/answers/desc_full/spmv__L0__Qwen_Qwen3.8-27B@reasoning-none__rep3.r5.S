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

	# Prologue: save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbp
	movq    %rsp, %rbp

	# Save arguments to callee-saved registers
	movq    %rdi, %r12          # r12 = nrows
	movq    %rdx, %r14          # r14 = rowptr
	movq    %rcx, %r15          # r15 = col
	movq    %r8,  %rbx          # rbx = val
	movq    %r9,  %r13          # r13 = x
	movq    24(%rbp), %r12      # Wait, r12 was nrows. Let me reassign.

	# Let me redo the register allocation more carefully:
	# Callee-saved: rbx, r12-r15, rbp (frame pointer)
	# Available: rbx, r12, r13, r14, r15
	# Need to store: nrows, rowptr, col, val, x, y (6 values)
	# rbp is used for frame pointer, so we have 5 registers: rbx, r12, r13, r14, r15
	# Let's use: r12=nrows, r13=rowptr, r14=col, r15=val, rbx=x
	# And y will be loaded from stack each time we need it, or stored in a local variable.

	# Let's restart with proper allocation:
	movq    %rdi, %r12          # r12 = nrows
	movq    %rdx, %r13          # r13 = rowptr
	movq    %rcx, %r14          # r14 = col
	movq    %r8,  %r15          # r15 = val
	movq    %r9,  %rbx          # rbx = x

	# y is at [rbp+8] in the current frame (after pushing 6 registers, y was at [rsp+8] before push, now it's at [rbp+8])
	# Wait, let me think about the stack layout:
	# Before prologue:
	#   [rsp] = return address (well, actually the caller's frame)
	#   [rsp+8] = y (6th argument)
	# After pushq %rbp, we have:
	#   [rsp] = old rbp
	#   [rsp+8] = y
	# After movq %rsp, %rbp:
	#   rbp points to old rbp
	#   [rbp] = old rbp
	#   [rbp+8] = y
	# But we pushed 5 more registers after that? No, we pushed 6 total including rbp.
	# Let me trace:
	# pushq %rbx       -> rsp -= 8
	# pushq %r12       -> rsp -= 8
	# pushq %r13       -> rsp -= 8
	# pushq %r14       -> rsp -= 8
	# pushq %r15       -> rsp -= 8
	# pushq %rbp       -> rsp -= 8
	# movq %rsp, %rbp  -> rbp = rsp
	# At this point:
	# [rbp] = old rbp
	# [rbp+8] = r15
	# [rbp+16] = r14
	# [rbp+24] = r13
	# [rbp+32] = r12
	# [rbp+40] = rbx
	# [rbp+48] = return address (from caller)
	# [rbp+56] = y (the 6th argument)
	# Wait, that's not right. The return address is at [rbp+48]? No.
	# Actually, the return address was pushed by the caller's call instruction, so it's below the arguments.
	# When spmv is called:
	#   [rsp] = return address
	#   [rsp+8] = y
	# After pushing 6 registers (48 bytes), rsp points to where the return address was.
	# So [rbp] = old rbp, and y is at [rbp+48+8] = [rbp+56]? No.
	# Let me be more careful. Before the call to spmv:
	#   Caller pushes return address to stack.
	#   So [rsp] = return address
	#   The arguments are passed in registers, except y which is at [rsp+8].
	# Wait no, in System V, for 7th and beyond arguments, they're on the stack. But here we only have 6 arguments:
	# nrows (rdi), ncols (rsi), rowptr (rdx), col (rcx), val (r8), x (r9), y (stack).
	# So y is the 7th argument, at [rsp+8] when spmv starts.
	# When spmv is called, the return address is at [rsp]. So:
	#   [rsp] = return address
	#   [rsp+8] = y
	# After pushq %rbx: [rsp] = rbx, [rsp+8] = old rsp value (return address), [rsp+16] = y
	# After pushq %r12: [rsp] = r12, [rsp+8] = rbx, [rsp+16] = return address, [rsp+24] = y
	# After pushq %r13: [rsp] = r13, [rsp+8] = r12, [rsp+16] = rbx, [rsp+24] = return address, [rsp+32] = y
	# After pushq %r14: [rsp] = r14, [rsp+8] = r13, [rsp+16] = r12, [rsp+24] = rbx, [rsp+32] = return address, [rsp+40] = y
	# After pushq %r15: [rsp] = r15, [rsp+8] = r14, [rsp+16] = r13, [rsp+24] = r12, [rsp+32] = rbx, [rsp+40] = return address, [rsp+48] = y
	# After pushq %rbp: [rsp] = rbp, [rsp+8] = r15, [rsp+16] = r14, [rsp+24] = r13, [rsp+32] = r12, [rsp+40] = rbx, [rsp+48] = return address, [rsp+56] = y
	# movq %rsp, %rbp: rbp = rsp
	# So y is at [rbp+56].

	# Let me just use a simpler approach. I'll store y in a local variable.
	subq    $8, %rsp
	movq    56(%rbp), %rax
	movq    %rax, (%rsp)        # Store y pointer on local stack

	xorl    %r10d, %r10d        # r10 = i (row index)

.Lrow_loop:
	cmpq    %r12, %r10
	jge     .Ldone               # if i >= nrows, done

	# s = 0.0
	pxor    %xmm0, %xmm0         # xmm0 = 0.0 (as double)

	# k_start = rowptr[i]
	movq    (%r13,%r10,8), %r11   # r11 = rowptr[i] = k_start

	# k_end = rowptr[i+1]
	movq    8(%r13,%r10,8), %rax  # rax = rowptr[i+1] = k_end

.Lcol_loop:
	cmpq    %rax, %r11
	jge     .Lstore_row           # if k >= k_end, store y[i]

	# col_idx = col[k]
	movq    (%r14,%r11,8), %rcx   # rcx = col[k]

	# x_val = x[col_idx]
	movsd   (%rbx,%rcx,8), %xmm1  # xmm1 = x[col[k]]

	# val_k * x_val
	mulsd   (%r15,%r11,8), %xmm1  # xmm1 = val[k] * x[col[k]]

	# s += val_k * x_val
	addsd   %xmm1, %xmm0

	# k++
	addq    $1, %r11
	jmp     .Lcol_loop

.Lstore_row:
	# y[i] = s
	movq    (%rsp), %rax         # Load y pointer
	movsd   %xmm0, (%rax,%r10,8)  # y[i] = s

	# i++
	addq    $1, %r10
	jmp     .Lrow_loop

.Ldone:
	# Epilogue: restore local variable and callee-saved registers
	addq    $8, %rsp
	popq    %rbp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
