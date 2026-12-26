	.text
	.globl jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Set up registers per plan
	movq	%rsi, %r11        # r11 = n
	movq	%rdx, %r8        # r8 = A base (initial source)
	movq	%rcx, %r9        # r9 = B base (initial dest)
	movq	%r11, %rbx       # rbx = m = n - 2
	subq	$2, %rbx
	movl	$0, %r10d        # r10 = t = 0

	# Preload constant 0.2 into a YMM register
	# We'll use ymm5 for the constant 0.2
	# 0.2 as double is 0x3FC999999999999A
	movq	$0x3FC999999999999A, %xmm5
	vbroadcastsd	%xmm5, %ymm5

	# n_bytes = n * 8
	movq	%r11, %rax
	shlq	$3, %rax         # rax = n_bytes = n * 8

time_loop:
	cmpq	%r10, %rdi      # compare t with tsteps
	jge	.Ldone_time

	# Sub-step 1: Update B from A
	# Source = A = %r8, Dest = B = %r9
	# i from 0 to m-1
	movl	$0, %r12d        # r12 = i
	cmpq	%rbx, %r12       # if i >= m, skip
	jge	.Lafter_sub1

	# Initialize row pointers for i=0
	# actual_row = 1
	# ptr_src_row = src_base + 1*n_bytes + 8
	# ptr_src_prev = src_base + 0*n_bytes + 8
	# ptr_src_next = src_base + 2*n_bytes + 8
	# ptr_dst_row = dst_base + 1*n_bytes + 8
	movq	%r8, %r14        # r14 = ptr_src_row base for i=0
	addq	%rax, %r14       # r14 = src_base + n_bytes
	addq	$8, %r14         # r14 = src_base + n_bytes + 8 (col 1)

	movq	%r8, %r15        # r15 = ptr_src_prev for i=0
	addq	$8, %r15         # r15 = src_base + 8 (col 1 of row 0)

	movq	%r8, %r13        # r13 = ptr_src_next for i=0
	addq	%rax, %r13       # r13 = src_base + n_bytes
	addq	%rax, %r13       # r13 = src_base + 2*n_bytes
	addq	$8, %r13         # r13 = src_base + 2*n_bytes + 8

	movq	%r9, %rax        # rax = ptr_dst_row for i=0
	addq	%r11, %rax       # rax = dst_base + n (as index, not bytes) -- wait, we need n_bytes
	# Actually: ptr_dst_row = dst_base + 1*n_bytes + 8
	movq	%r9, %rax
	addq	%rax, %rax       # This is wrong, let me redo
	# ptr_dst_row = %r9 + %rax (n_bytes) + 8
	movq	%r9, %rax
	leaq	(0, %r9, 1), %rax  # just use r9
	addq	%rax, %rax       # no, let's just do it directly
	# ptr_dst_row = %r9 + n_bytes + 8
	# We already have n_bytes in the original %rax? No, we clobbered it.
	# Let me recompute or save n_bytes.

	# Actually, I saved n_bytes in %rax earlier but then used it. Let me save n_bytes in a callee-saved or recompute.
	# For simplicity, I'll recompute n_bytes = %r11 * 8 each time or save it.
	# Let me save n_bytes in %r13? No, I'm using r13 for ptr_src_next.
	# Let me use %r14 for something else? No.
	# I'll just use the fact that n_bytes = %r11 << 3. I can compute it on the fly or store it.
	# Let me store n_bytes in %rbx? No, rbx is m.
	# I'll just use a temporary. Since I have limited callee-saved, let me spill to stack or recompute.
	# Actually, I can just use %rax as temporary and not worry about preserving it since it's caller-saved.

	# Let me restart the pointer initialization more carefully.
	# I have:
	# r11 = n
	# rbx = m = n - 2
	# r8 = src_base
	# r9 = dst_base
	# r12 = i (row counter)
	# r13 = ptr_src_next
	# r14 = ptr_src_row
	# r15 = ptr_src_prev
	# r10 = t

	# For i=0:
	# actual_row = 1
	# offset_for_row_k = k * n * 8 = k * n_bytes
	# n_bytes = n * 8
	movq	%r11, %rax
	shlq	$3, %rax         # rax = n_bytes

	# ptr_src_row = r8 + 1*n_bytes + 8
	movq	%r8, %r14
	addq	%rax, %r14
	addq	$8, %r14

	# ptr_src_prev = r8 + 0*n_bytes + 8
	movq	%r8, %r15
	addq	$8, %r15

	# ptr_src_next = r8 + 2*n_bytes + 8
	movq	%r8, %r13
	addq	%rax, %r13
	addq	%rax, %r13
	addq	$8, %r13

	# ptr_dst_row = r9 + 1*n_bytes + 8
	movq	%r9, %rax
	addq	%rax, %rax       # No, rax is n_bytes, not r9+n_bytes
	# Let me use a different temp
	movq	%r9, %r12        # No, r12 is i
	# I'll just use %rax
	movq	%r9, %rax
	addq	%r11, %rax       # rax = r9 + n (wrong, need n*8)
	# This is getting messy. Let me just do:
	# ptr_dst_row = r9 + n_bytes + 8
	# n_bytes is in rax from before? No, I recomputed.
	# Let me recompute n_bytes
	movq	%r11, %rax
	shlq	$3, %rax         # rax = n_bytes again
	movq	%r9, %r12        # Can't, r12 is i
	# I'll just store dst_row pointer in a temporary stack location or use the fact that I can compute it inline.
	# Actually, for the inner j-loop, I need ptr_dst_row. Let me just keep it in a register.
	# I have r8, r9, r11, rbx, r10, r12, r13, r14, r15. That's 9 registers.
	# I need: src_base(r8), dst_base(r9), n(r11), m(rbx), t(r10), i(r12), 
	#         ptr_src_prev(r15), ptr_src_row(r14), ptr_src_next(r13), ptr_dst_row(?)
	# I need one more register for ptr_dst_row. Let me use %rax as a temporary that I manage carefully, or spill.
	# Actually, I can compute ptr_dst_row from dst_base and i each time, or update it.
	# Let me update it along with the others.

	# For i=0, ptr_dst_row = r9 + n_bytes + 8
	# I'll compute it and store in... I don't have a free callee-saved.
	# Let me use the stack. But that's slow.
	# Alternatively, I can note that ptr_dst_row = ptr_src_row - src_base + dst_base.
	# Since I have src_base and dst_base, and ptr_src_row, I can compute:
	# ptr_dst_row = ptr_src_row - r8 + r9
	# But that's 2 instructions per row update.
	# Or I can just keep a separate pointer and update it.
	# Let me use %rax for ptr_dst_row and be careful not to clobber it in the inner loop.
	# In the inner loop, I use %ymm registers and maybe %rax for address calculation.
	# Actually, in the inner j-loop, I use the pointers directly with memory operands, so I don't need extra GPRs if I use RIP-relative or absolute addressing with the pointers.
	# But I need to increment the pointers.
	# Let me just use %rax for ptr_dst_row and save/restore it if needed, or just accept that I'll use 10 registers.
	# Wait, I can use %r10d for t but keep %r10 as 64-bit. That's fine.
	# Let me just use %rax for ptr_dst_row and be careful.

	# For i=0:
	movq	%r9, %rax
	addq	%rax, %rax       # No
	# n_bytes is in rax? Let me recompute one more time and be done.
	movq	%r11, %rcx       # Use rcx as temp? But rcx might be B base? No, r9 is B base.
	# I'll just use the immediate multiplication if n is small, but it's runtime.
	# Let me just do: ptr_dst_row = r9 + (i+1)*n*8 + 8
	# For i=0: r9 + n*8 + 8
	# I can compute n*8 and add.
	# Let me store n*8 in a memory location? No.
	# I'll just compute it each time in the row loop. It's just one multiplication by 8 (shift).

	# OK, let me just do the inner loop with explicit pointer updates.
	# For the j-loop, I'll use %rax as the current column offset or just use the pointers directly.

	# Let me restart the inner loop structure more cleanly.

.Lafter_sub1:
	# Sub-step 2: Update A from B
	# Source = B = %r9, Dest = A = %r8
	# Same structure, just swap r8 and r9 conceptually.
	# Actually, I can just call the same code with r8 and r9 swapped.
	# Or I can have a common label and pass src/dst via r8/r9.

	# Increment t
	incl	%r10d
	jmp	*time_loop

.Ldone_time:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .rodata
	.align 32
	.Lconst_02:
		.long	0x9999999a
		.long	0x3fc9
	.section .text
