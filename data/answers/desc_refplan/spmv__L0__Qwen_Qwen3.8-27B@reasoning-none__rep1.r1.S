	.text
	.globl spmv
	.type spmv, @function
spmv:
	pushq	%rbp
	movq	%rsp, %rbp

	# Save the 7th argument (y) which is on the stack
	# Before pushing rbp, the 7th arg was at 8(%rsp).
	# After pushing rbp, the 7th arg is at 16(%rsp) in terms of the new rsp? No.
	# Let's trace:
	# Entry: rsp points to 7th arg (at 0(%rsp)? No, 7th arg is at 8(%rsp) if we consider the 6 args in registers).
	# System V AMD64: args 1-6 in rdi, rsi, rdx, rcx, r8, r9. Arg 7+ on stack.
	# At entry, rsp points to the stack slot for the 7th argument? No, the 7th argument is at 8(%rsp) because the return address is at 0(%rsp).
	# So y is at 8(%rsp).
	# We push rbp. Now rsp points to where rbp was. The old rsp is at 8(%rsp)? No.
	# Old rsp = New rsp + 8.
	# So the 7th argument (at Old rsp + 8) is now at New rsp + 16.
	# Let's just load it before pushing rbp, or use the offset correctly.
	
	# Actually, simpler approach: load y into a callee-saved register before touching rsp, or just calculate the offset.
	# Let's reload the plan.
	
	# Args:
	# rdi: nrows
	# rsi: ncols
	# rdx: rowptr
	# rcx: col
	# r8: val
	# r9: x
	# 8(%rsp): y

	movq	%rdi, %r10		# nrows
	movq	%rdx, %r11		# rowptr
	movq	%rcx, %r12		# col
	movq	%r8,	%r13		# val
	movq	%r9,	%r14		# x
	movq	8(%rsp), %r15		# y

	# We don't actually need rbp, but it's good practice.
	# We can just use rsp for stack if needed, but we don't need stack.
	# Let's avoid push rbp to keep it simple and fast, or just handle it.
	# The previous crash was likely due to incorrect stack offset or clobbering.
	# Let's restart with a clean slate.

	# I will rewrite the whole thing carefully.

	# Arguments on entry:
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# 8(%rsp) = y

	# We will use:
	# %r10 = nrows
	# %r11 = rowptr
	# %r12 = col
	# %r13 = val
	# %r14 = x
	# %r15 = y

	# Loop variables:
	# %rax = i (row index)
	# %rcx = k (current column index in CSR arrays)
	# %rdx = end (rowptr[i+1])

	# We need to be careful about clobbering.
	# System V: rdi, rsi, rdx, rcx, r8, r9, r10, r11, r12, r13, r14, r15 are caller-saved (except r12-r15 are callee-saved).
	# Wait! r12, r13, r14, r15 are callee-saved. If I use them, I MUST save and restore them, or I am violating the ABI.
	# rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.
	# So I can freely use rdi, rsi, rdx, rcx, r8, r9, r10, r11.
	# I cannot use r12, r13, r14, r15 without saving/restoring.

	# Revised register allocation:
	# %rdi = nrows (caller-saved, ok)
	# %rsi = rowptr (caller-saved, ok) -- wait, rsi was ncols, I don't need ncols.
	# Let's map inputs to caller-saved regs only to avoid saving.
	
	# rdi = nrows
	# rsi = rowptr (was ncols, don't need it)
	# rdx = col (was rowptr, need to swap)
	# rcx = val (was col, need to swap)
	# r8  = x (was val, need to swap)
	# r9  = y (from stack)
	
	# This is getting messy. Let's just save the callee-saved regs if I use them, or stick to caller-saved.
	
	# Caller-saved: rdi, rsi, rdx, rcx, r8, r9, r10, r11
	# I need 6 pointers: rowptr, col, val, x, y, nrows.
	# That's 6 things. I have 8 caller-saved regs.
	
	# Let's assign:
	# %rdi = nrows
	# %rsi = rowptr
	# %rdx = col
	# %rcx = val
	# %r8  = x
	# %r9  = y (loaded from stack)
	# %rax = i
	# %r10 = k
	# %r11 = end (rowptr[i+1])
	# %xmm0 = sum
	# %xmm1, %xmm2 = temps
	
	# This works! No callee-saved regs needed.

	# Entry:
	# rdi = nrows
	# rsi = ncols (ignore)
	# rdx = rowptr
	# rcx = col
	# r8 = val
	# r9 = x
	# 8(%rsp) = y

	movq	%rdi, %r10		# Save nrows? No, rdi is caller-saved, but I'm about to use rdi for i?
	# Let's use rax for i.
	# So:
	# %rax = i
	# %rdi = nrows (keep for loop count)
	# %rsi = rowptr (was ncols, overwrite)
	# %rdx = col (was rowptr, overwrite)
	# %rcx = val (was col, overwrite)
	# %r8  = x (was val, overwrite)
	# %r9  = y (from stack)
	
	# Wait, I need rowptr, col, val, x, y, nrows.
	# Inputs: rdi(nrows), rsi(ncols), rdx(rowptr), rcx(col), r8(val), r9(x), [rsp+8](y)
	
	# Let's move them to dedicated caller-saved regs:
	# %rdi = nrows
	# %rsi = rowptr (from rdx)
	# %rdx = col (from rcx)
	# %rcx = val (from r8)
	# %r8  = x (from r9)
	# %r9  = y (from stack)
	
	# Then I use:
	# %rax = i
	# %r10 = k
	# %r11 = end

	# This is clean.

	# Let's write it.

	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Save original arguments to caller-saved registers
	movq	%rdx, %rsi		# rowptr -> rsi
	movq	%rcx, %rdx		# col -> rdx
	movq	%r8, %rcx		# val -> rcx
	movq	%r9, %r8		# x -> r8
	movq	8(%rsp), %r9		# y -> r9

	xorl	%eax, %eax		# i = 0

.Lrow_loop:
	cmpq	%rdi, %rax		# if i >= nrows, done
	jge	.Ldone

	# k = rowptr[i]
	# rowptr is in rsi
	movq	(%rsi,%rax,8), %r10		# r10 = k = rowptr[i]
	
	# end = rowptr[i+1]
	movq	8(%rsi,%rax,8), %r11		# r11 = end = rowptr[i+1]

	pxor	%xmm0, %xmm0		# sum = 0.0

.Linner_loop:
	cmpq	%r11, %r10		# if k >= end, done
	jge	.Linner_done

	# col_k = col[k]
	# col is in rdx
	movq	(%rdx,%r10,8), %r10		# Oops, r10 is k. I need a temp for col_k.
	
	# Let's use r10 for k, and I need a reg for col_k.
	# I can use rbx? No, rbx is callee-saved.
	# I can use rbp? Callee-saved.
	# I can use rsp? No.
	# I have used rax, r10, r11.
	# I have rdi, rsi, rdx, rcx, r8, r9 available for pointers.
	# I need a temp for col_k.
	# I can reuse r10 after I've used it for addressing?
	# movq (%rdx, r10, 8), r10 # r10 = col[k]
	# Then I need to do val[k] * x[col_k].
	# val is in rcx. I need k for val[k]. But I overwrote r10 (which was k) with col_k.
	# So I lost k.
	
	# I need two regs for k and col_k.
	# Let's use r10 for k, and r11 for end.
	# I need a 3rd reg for col_k.
	# Can I use rbx? If I save/restore rbx, it's fine.
	# Or I can use a different strategy.
	
	# Let's save rbx and rbp? Or just use rbx.
	# Actually, I can just use the stack? No, that's slow.
	# Let's just save rbx.

	pushq %rbx
	# Now I can use rbx for col_k.

	movq	%rdi, %r10		# Wait, r10 was used for k. Let's restart register allocation properly.

	# OK, new plan:
	# Save rbx.
	# rdi = nrows
	# rsi = rowptr
	# rdx = col
	# rcx = val
	# r8 = x
	# r9 = y
	# rax = i
	# rbx = k
	# r11 = end
	# r10 = col_k

	# This uses: rdi, rsi, rdx, rcx, r8, r9, rax, rbx, r11, r10.
	# All are caller-saved except rbx.
	# So I just need to push/pop rbx.

	# Let's rewrite spmv.

	.text
	.globl spmv
	.type spmv, @function
spmv:
	pushq	%rbx

	movq	%rdx, %rsi		# rowptr -> rsi
	movq	%rcx, %rdx		# col -> rdx
	movq	%r8, %rcx		# val -> rcx
	movq	%r9, %r8		# x -> r8
	movq	8(%rsp), %r9		# y -> r9 (note: rsp changed by push, so this is correct? No!)
	
	# Wait, 8(%rsp) was y at entry.
	# After pushq %rbx, rsp is decremented by 8.
	# So the old 8(%rsp) is now at 16(%rsp).
	# Let's load y before pushing rbx.

	movq	8(%rsp), %r9		# y -> r9
	pushq	%rbx

	movq	%rdx, %rsi		# rowptr -> rsi
	movq	%rcx, %rdx		# col -> rdx
	movq	%r8, %rcx		# val -> rcx
	movq	%r9, %r8		# x -> r8
	# r9 is now y (loaded before push, so it's safe)

	xorl	%eax, %eax		# i = 0

.Lrow_loop:
	cmpq	%rdi, %rax		# if i >= nrows, done
	jge	.Ldone

	# k = rowptr[i]
	movq	(%rsi,%rax,8), %rbx		# rbx = k = rowptr[i]
	
	# end = rowptr[i+1]
	movq	8(%rsi,%rax,8), %r11		# r11 = end = rowptr[i+1]

	pxor	%xmm0, %xmm0		# sum = 0.0

.Linner_loop:
	cmpq	%r11, %rbx		# if k >= end, done
	jge	.Linner_done

	# col_k = col[k]
	movq	(%rdx,%rbx,8), %r10		# r10 = col[k]

	# val_k = val[k]
	movsd	(%rcx,%rbx,8), %xmm1		# xmm1 = val[k]

	# x_col = x[col_k]
	movsd	(%r8,%r10,8), %xmm2		# xmm2 = x[col_k]

	# sum += val_k * x_col
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rbx
	jmp	.Linner_loop

.Linner_done:
	# y[i] = sum
	movsd	%xmm0, (%r9,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	ret

	.size spmv, .-spmv
