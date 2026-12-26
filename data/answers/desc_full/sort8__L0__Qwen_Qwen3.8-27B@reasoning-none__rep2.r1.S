	.text
	.globl sort8
	.type sort8, @function

sort8:
	# Arguments: %rdi = n, %rsi = a
	# System V calling convention: we must preserve callee-saved registers
	# %rbx, %rbp, %r12, %r13, %r14, %r15

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	# Arguments: %rdi = n, %rsi = a
	movq %rsi, %rax       # rax = base pointer a
	movq %rdi, %rcx       # rcx = n
	shrq $3, %rcx         # rcx = n / 8 = number of groups

	# Loop over groups
.Louter:
	testq %rcx, %rcx
	je .Ldone
	decq %rcx

	movq %rax, %r8        # r8 = v = a + g (current group pointer)

	# Load 8 longs into scalar registers.
	# Register allocation:
	# r9  = v[0]
	# r10 = v[1]
	# r11 = v[2]
	# rbx = v[3]
	# r12 = v[4]
	# r13 = v[5]
	# r14 = v[6]
	# r15 = v[7]
	# rbp = base pointer for storing back (we need it, so save/restore rbp)
	movq %r8, %rbp        # rbp = v

	movq 0(%rbp), %r9
	movq 8(%rbp), %r10
	movq 16(%rbp), %r11
	movq 24(%rbp), %rbx
	movq 32(%rbp), %r12
	movq 40(%rbp), %r13
	movq 48(%rbp), %r14
	movq 56(%rbp), %r15

	# Now perform the 19 compare-and-swap operations.
	# NET array:
	# 0:  {0, 1} -> r9, r10
	# 1:  {2, 3} -> r11, rbx
	# 2:  {4, 5} -> r12, r13
	# 3:  {6, 7} -> r14, r15
	# 4:  {0, 2} -> r9, r11
	# 5:  {1, 3} -> r10, rbx
	# 6:  {4, 6} -> r12, r14
	# 7:  {5, 7} -> r13, r15
	# 8:  {1, 2} -> r10, r11
	# 9:  {5, 6} -> r13, r14
	# 10: {0, 4} -> r9, r12
	# 11: {3, 7} -> rbx, r15
	# 12: {1, 5} -> r10, r13
	# 13: {2, 6} -> r11, r14
	# 14: {1, 4} -> r10, r12
	# 15: {3, 6} -> rbx, r14
	# 16: {2, 4} -> r11, r12
	# 17: {3, 5} -> rbx, r13
	# 18: {3, 4} -> rbx, r12

	# For each (i, j): if reg_i > reg_j, swap them.
	# cmpq src, dst sets flags as if dst - src
	# We want to swap if first > second, i.e., if reg_i > reg_j
	# So cmpq reg_j, reg_i: sets flags as reg_i - reg_j
	# If reg_i > reg_j, result is positive, so jg would work.
	# Actually: cmpq %rj, %ri sets flags for ri - rj.
	# If ri > rj, then ri - rj > 0, so we want to swap.
	# jg (jump if greater) works for signed.

	# 0: {0, 1} -> r9, r10
	cmpq %r10, %r9
	jbe .Lcs0_done
	xchgq %r9, %r10
.Lcs0_done:

	# 1: {2, 3} -> r11, rbx
	cmpq %rbx, %r11
	jbe .Lcs1_done
	xchgq %r11, %rbx
.Lcs1_done:

	# 2: {4, 5} -> r12, r13
	cmpq %r13, %r12
	jbe .Lcs2_done
	xchgq %r12, %r13
.Lcs2_done:

	# 3: {6, 7} -> r14, r15
	cmpq %r15, %r14
	jbe .Lcs3_done
	xchgq %r14, %r15
.Lcs3_done:

	# 4: {0, 2} -> r9, r11
	cmpq %r11, %r9
	jbe .Lcs4_done
	xchgq %r9, %r11
.Lcs4_done:

	# 5: {1, 3} -> r10, rbx
	cmpq %rbx, %r10
	jbe .Lcs5_done
	xchgq %r10, %rbx
.Lcs5_done:

	# 6: {4, 6} -> r12, r14
	cmpq %r14, %r12
	jbe .Lcs6_done
	xchgq %r12, %r14
.Lcs6_done:

	# 7: {5, 7} -> r13, r15
	cmpq %r15, %r13
	jbe .Lcs7_done
	xchgq %r13, %r15
.Lcs7_done:

	# 8: {1, 2} -> r10, r11
	cmpq %r11, %r10
	jbe .Lcs8_done
	xchgq %r10, %r11
.Lcs8_done:

	# 9: {5, 6} -> r13, r14
	cmpq %r14, %r13
	jbe .Lcs9_done
	xchgq %r13, %r14
.Lcs9_done:

	# 10: {0, 4} -> r9, r12
	cmpq %r12, %r9
	jbe .Lcs10_done
	xchgq %r9, %r12
.Lcs10_done:

	# 11: {3, 7} -> rbx, r15
	cmpq %r15, %rbx
	jbe .Lcs11_done
	xchgq %rbx, %r15
.Lcs11_done:

	# 12: {1, 5} -> r10, r13
	cmpq %r13, %r10
	jbe .Lcs12_done
	xchgq %r10, %r13
.Lcs12_done:

	# 13: {2, 6} -> r11, r14
	cmpq %r14, %r11
	jbe .Lcs13_done
	xchgq %r11, %r14
.Lcs13_done:

	# 14: {1, 4} -> r10, r12
	cmpq %r12, %r10
	jbe .Lcs14_done
	xchgq %r10, %r12
.Lcs14_done:

	# 15: {3, 6} -> rbx, r14
	cmpq %r14, %rbx
	jbe .Lcs15_done
	xchgq %rbx, %r14
.Lcs15_done:

	# 16: {2, 4} -> r11, r12
	cmpq %r12, %r11
	jbe .Lcs16_done
	xchgq %r11, %r12
.Lcs16_done:

	# 17: {3, 5} -> rbx, r13
	cmpq %r13, %rbx
	jbe .Lcs17_done
	xchgq %rbx, %r13
.Lcs17_done:

	# 18: {3, 4} -> rbx, r12
	cmpq %r12, %rbx
	jbe .Lcs18_done
	xchgq %rbx, %r12
.Lcs18_done:

	# Store back:
	movq %r9, 0(%rbp)
	movq %r10, 8(%rbp)
	movq %r11, 16(%rbp)
	movq %rbx, 24(%rbp)
	movq %r12, 32(%rbp)
	movq %r13, 40(%rbp)
	movq %r14, 48(%rbp)
	movq %r15, 56(%rbp)

	# Advance to next group
	addq $64, %rax         # 8 * 8 bytes = 64 bytes

	jmp .Louter

.Ldone:
	# Restore callee-saved registers
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx

	ret

	.size sort8, .-sort8
