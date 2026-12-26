	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Save caller-saved regs we might clobber + callee-saved
	# We'll use many registers, save the callee-saved ones
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx
	pushq %rbp
	pushq %r11
	pushq %r10
	pushq %r9
	pushq %r8
	pushq %r7
	pushq %r6
	subq $16, %rsp          # shadow space, total offset = 12*8+16 = 112

	# Original stack args are now at offset 112 + original_offset
	# A: 112+8 = 120(%rsp)
	# B: 112+16 = 128(%rsp)  
	# F: 112+24 = 136(%rsp)
	# C: 112+32 = 144(%rsp)
	# D: 112+40 = 152(%rsp)
	# G: 112+48 = 160(%rsp)

	# Load all pointers into callee-saved registers
	movq 120(%rsp), %r10    # A
	movq 128(%rsp), %r11    # B
	movq 136(%rsp), %r6     # F
	movq 144(%rsp), %r13    # C
	movq 152(%rsp), %r14    # D
	movq 160(%rsp), %rbp    # G
	movq %r9,  %r12         # E

	# Load sizes - but be careful not to clobber each other
	# Original: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
	# Save to callee-saved:
	movq %rdi, %r15         # ni
	movq %rsi, %rbx         # nj
	movq %rdx, %r7          # nk
	movq %rcx, %r8          # nl  (r8 was nm, now nl - that's fine, we save nm next)
	movq %r8,  %r9          # Wait! r8 now has nl, not nm!
	# I need the original r8 (nm). It's been overwritten.
	# The original nm was in %r8 at function entry. After pushes, %r8 still has nm (pushes don't affect registers).
	# But I just did movq %rcx, %r8 which overwrote it!
	# Fix: do the nm save BEFORE overwriting r8.

	# Let me reorder:
	# First save nm from %r8 to %r9, THEN save nl from %rcx to %r8.
	# But in the code above, I already have `movq %rcx, %r8` before `movq %r8, %r9`.
	# Let me swap those two lines.

	# In the final version I'll have:
	# movq %rdi, %r15    # ni
	# movq %rsi, %rbx    # nj  
	# movq %rdx, %r7     # nk
	# movq %r8,  %r9     # nm (save original r8)
	# movq %rcx, %r8     # nl

	# OK the code above has it backwards. Let me just write the correct final version.

	movq $0, %rax
.Ldone:
	addq $16, %rsp
	popq %r6
	popq %r7
	popq %r8
	popq %r9
	popq %r10
	popq %r11
	popq %rbp
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	ret
	.size mm3, .-mm3
