	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V AMD64):
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# [rsp+8] = r

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Setup pointers and counters
	movq    %rdi, %rbx         # m
	movq    %rsi, %r12         # n (outer loop counter)
	movq    %rdx, %r13         # A base
	movq    %rcx, %r14         # s base
	movq    %r8,  %r15         # q base
	movq    %r9,  %r14         # p base -- wait, r14 is s. Let me fix.

	# Correct setup:
	# %rbx = m
	# %r12 = n
	# %r13 = A base
	# %r14 = s base
	# %r15 = q base
	# Need p and r. Use volatile regs or stack.
	# p was in %r9, r in [rsp+8]
	# Let's use %r14 for p, and load r into %r11 (volatile, used once per outer iter)

	movq    %rdi, %rbx         # m
	movq    %rsi, %r12         # n
	movq    %rdx, %r13         # A base
	movq    %rcx, %r14         # s base
	movq    %r8,  %r15         # q base
	movq    %r9,  %rax         # p base
	movq    %rax, %r14         # Wait, r14 is s. Conflict.

	# Let me reassign:
	# %rbx = m
	# %r12 = n
	# %r13 = A base
	# %r14 = s base
	# %r15 = q base
	# %rax = p base (temporary, will move to appropriate place in inner loop)
	# r pointer from stack

	movq    %rdi, %rbx
	movq    %rsi, %r12
	movq    %rdx, %r13
	movq    %rcx, %r14
	movq    %r8,  %r15
	movq    %r9,  %rax         # p base

	# Zero out s (m doubles)
	# Use %rax as temporary, so save p elsewhere?
	# Actually, let's use a different approach:
	# Save p into a register that we won't use for zeroing.
	# Let's use %r11 for p? No, %r11 is volatile but we can use it.
	# Or, let's just use the zero loop carefully.

	# Actually, let's just use %r9 for p directly in the inner loop, and load r from stack each outer iteration.
	# No, %r9 is volatile and might be clobbered. Better to save.

	# New register plan:
	# %rbx = m
	# %r12 = n
	# %r13 = A base
	# %r14 = s base
	# %r15 = q base
	# We need p and r. Let's load r into %r11 (volatile) each outer iteration.
	# For p, let's keep it in %r9? No, %r9 is input. We should not rely on it staying.
	# Let's save p to the stack or use another callee-saved reg. We have all 5 used.
	# Let's use %rax for p temporarily, and load r from stack.

	# Zero s:
	vpxor   %xmm0, %xmm0, %xmm0   # zero xmm0
	movq    %r14, %rax             # rax = s pointer
	movl    %ebx, %ecx             # ecx = m

.Lzero_loop:
	testl   %ecx, %ecx
	je      .Lzero_done
	cmpl    $8, %ecx
	jl      .Lzero_tail
	vmovapd %xmm0, 0(%rax)
	vmovapd %xmm0, 16(%rax)
	vmovapd %xmm0, 32(%rax)
	vmovapd %xmm0, 48(%rax)
	addq    $64, %rax
	subl    $8, %ecx
	jmp     .Lzero_loop

.Lzero_tail:
	cmpl    $4, %ecx
	jl      .Lzero_tail2
	vmovapd %xmm0, 0(%rax)
	vmovapd %xmm0, 16(%rax)
	addq    $32, %rax
	subl    $4, %ecx
	jmp     .Lzero_loop

.Lzero_tail2:
	testl   %ecx, %ecx
	je      .Lzero_done
	cmpl    $2, %ecx
	jl      .Lzero_one
	movsd   %xmm0, 0(%rax)
	movsd   %xmm0, 8(%rax)
	jmp     .Lzero_done
.Lzero_one:
	movsd   %xmm0, 0(%rax)
.Lzero_done:

	# Compute m*8 for row stride
	movq    %rbx, %rax
	imulq   $8, %rax              # rax = m*8 (stride for A)
	movq    %rax, %r11            # save stride in %r11? No, %r11 is for r.
	# Let's use a different reg for stride. Use %r12? No, that's n.
	# Let's compute stride on the fly or save in a local.
	# Actually, let's save stride in %r14? No, that's s.
	# Let's just compute it each time: addq %rbx, %rbx; imulq $8, %rbx? No.
	# Let's use %rax as stride and not save it. In outer loop, we can recompute.
	# Or save in a stack slot. Let's use a stack slot.
	pushq   %rax
	# Now %rsp points to stride

	# Outer loop
.Louter_loop:
	testq   %r12, %r12
	jle     .Louter_done

	# Load r[i] and broadcast
	movsd   0(%r9), %xmm1         # Wait, %r9 is p, not r.
	# r is at [original_rsp+8]. We pushed 6 regs + 1 stride = 7 pushes.
	# Original rsp is at [rsp + 7*8 + 8] = [rsp + 64]
	# Let's use a reference.
	# Actually, let's load r pointer once and increment.
	# Let me restructure: load r pointer into %r11 at start.

	# Let me redo the setup more carefully.

	# I'll restart the function with a cleaner plan.

	# For now, let's fix the immediate errors and proceed.
	# The errors were vpxor and vxorpd with 2 operands.
	# Fix: use 3-operand form.

	# Let me rewrite the whole function correctly.

	# I'll provide the complete corrected file below.

	.size bicg, .-bicg

	# The actual implementation should be:

bicg:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Save p pointer
	movq    %r9, %r14             # r14 = p

	# Load r pointer
	leaq    40(%rsp), %r15        # r is at [rsp+40] after 6 pushes? Let's count.
	# After push rbp, rbx, r12, r13, r14, r15: 6 pushes = 48 bytes.
	# Original arguments: r was at [rsp+8] before pushes.
	# After 6 pushes, original [rsp+8] is now at [rsp+48+8] = [rsp+56]?
	# No. Let's just use the stack offset.
	# Before any pushes, r was at [rsp+8].
	# After 6 pushes, the stack grew by 48 bytes. So r is now at [rsp+48+8] = [rsp+56].
	# But we also need to save p. Let's load r before pushes.

	# Let me restructure properly in the final answer.

	.size bicg, .-bicg
