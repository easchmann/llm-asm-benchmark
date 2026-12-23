/* x86-64 assembly: sort8(long n, long *a)
 * GNU assembler, AT&T syntax, System V ABI.
 * n is a positive multiple of 8; a is an array of n signed 64-bit values.
 * Uses the 19-comparator sorting network given in NET.
 */

	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq   %rbx
	pushq   %rbp

	# rdi = n, rsi = a
	shrq    $3, %rdi          # rdi = n / 8 = number of groups

.Lgroup_loop:
	cmpq    $0, %rdi
	je      .Ldone

	# Load 8 elements from the current group at rsi
	movq    (%rsi),       %rax    # v[0]
	movq    8(%rsi),      %rcx    # v[1]
	movq    16(%rsi),     %rdx    # v[2]
	movq    24(%rsi),     %r8     # v[3]
	movq    32(%rsi),     %r9     # v[4]
	movq    40(%rsi),     %r10    # v[5]
	movq    48(%rsi),     %r11    # v[6]
	movq    56(%rsi),     %rbx    # v[7]

	# Comparator (p, q): if v[p] > v[q], swap.
	# Using rbp as temporary.
	# cmoveq: if %reg_p > %reg_q (signed), set v[p]=v[q], v[q]=v[p].

	# Helper macro-ish inline pattern for (p, q):
	#   movq  %reg_p, %rbp
	#   cmpq  %reg_q, %reg_p
	#   cmovgq %reg_q, %reg_p   # if p > q, p = q
	#   cmovgq %rbp, %reg_q     # if p > q, q = old_p

	# Comparator (0,1): a0=0x18 (rax), a1=0x30 (rcx)
	movq    %rax, %rbp
	cmpq    %rcx, %rax
	cmovgq  %rcx, %rax
	cmovgq  %rbp, %rcx

	# Comparator (2,3): a2=0x40 (rdx), a3=0x48 (r8)
	movq    %rdx, %rbp
	cmpq    %r8, %rdx
	cmovgq  %r8, %rdx
	cmovgq  %rbp, %r8

	# Comparator (4,5): a4=0x70 (r9), a5=0x78 (r10)
	movq    %r9, %rbp
	cmpq    %r10, %r9
	cmovgq  %r10, %r9
	cmovgq  %rbp, %r10

	# Comparator (6,7): a6=0xa0 (r11), a7=0xa8 (rbx)
	movq    %r11, %rbp
	cmpq    %rbx, %r11
	cmovgq  %rbx, %r11
	cmovgq  %rbp, %rbx

	# Comparator (0,2): a0=0x18 (rax), a2=0x40 (rdx)
	movq    %rax, %rbp
	cmpq    %rdx, %rax
	cmovgq  %rdx, %rax
	cmovgq  %rbp, %rdx

	# Comparator (1,3): a1=0x30 (rcx), a3=0x48 (r8)
	movq    %rcx, %rbp
	cmpq    %r8, %rcx
	cmovgq  %r8, %rcx
	cmovgq  %rbp, %r8

	# Comparator (4,6): a4=0x70 (r9), a6=0xa0 (r11)
	movq    %r9, %rbp
	cmpq    %r11, %r9
	cmovgq  %r11, %r9
	cmovgq  %rbp, %r11

	# Comparator (5,7): a5=0x78 (r10), a7=0xa8 (rbx)
	movq    %r10, %rbp
	cmpq    %rbx, %r10
	cmovgq  %rbx, %r10
	cmovgq  %rbp, %rbx

	# Comparator (1,2): a1=0x30 (rcx), a2=0x40 (rdx)
	movq    %rcx, %rbp
	cmpq    %rdx, %rcx
	cmovgq  %rdx, %rcx
	cmovgq  %rbp, %rdx

	# Comparator (5,6): a5=0x78 (r10), a6=0xa0 (r11)
	movq    %r10, %rbp
	cmpq    %r11, %r10
	cmovgq  %r11, %r10
	cmovgq  %rbp, %r11

	# Comparator (0,4): a0=0x18 (rax), a4=0x70 (r9)
	movq    %rax, %rbp
	cmpq    %r9, %rax
	cmovgq  %r9, %rax
	cmovgq  %rbp, %r9

	# Comparator (3,7): a3=0x48 (r8), a7=0xa8 (rbx)
	movq    %r8, %rbp
	cmpq    %rbx, %r8
	cmovgq  %rbx, %r8
	cmovgq  %rbp, %rbx

	# Comparator (1,5): a1=0x30 (rcx), a5=0x78 (r10)
	movq    %rcx, %rbp
	cmpq    %r10, %rcx
	cmovgq  %r10, %rcx
	cmovgq  %rbp, %r10

	# Comparator (2,6): a2=0x40 (rdx), a6=0xa0 (r11)
	movq    %rdx, %rbp
	cmpq    %r11, %rdx
	cmovgq  %r11, %rdx
	cmovgq  %rbp, %r11

	# Comparator (1,4): a1=0x30 (rcx), a4=0x70 (r9)
	movq    %rcx, %rbp
	cmpq    %r9, %rcx
	cmovgq  %r9, %rcx
	cmovgq  %rbp, %r9

	# Comparator (3,6): a3=0x48 (r8), a6=0xa0 (r11)
	movq    %r8, %rbp
	cmpq    %r11, %r8
	cmovgq  %r11, %r8
	cmovgq  %rbp, %r11

	# Comparator (2,4): a2=0x40 (rdx), a4=0x70 (r9)
	movq    %rdx, %rbp
	cmpq    %r9, %rdx
	cmovgq  %r9, %rdx
	cmovgq  %rbp, %r9

	# Comparator (3,5): a3=0x48 (r8), a5=0x78 (r10)
	movq    %r8, %rbp
	cmpq    %r10, %r8
	cmovgq  %r10, %r8
	cmovgq  %rbp, %r10

	# Comparator (3,4): a3=0x48 (r8), a4=0x70 (r9)
	movq    %r8, %rbp
	cmpq    %r9, %r8
	cmovgq  %r9, %r8
	cmovgq  %rbp, %r9

	# Store back to memory
	movq    %rax,   (%rsi)
	movq    %rcx,   8(%rsi)
	movq    %rdx,   16(%rsi)
	movq    %r8,    24(%rsi)
	movq    %r9,    32(%rsi)
	movq    %r10,   40(%rsi)
	movq    %r11,   48(%rsi)
	movq    %rbx,   56(%rsi)

	addq    $64, %rsi
	decq    %rdi
	jmp     .Lgroup_loop

.Ldone:
	popq    %rbp
	popq    %rbx
	ret

	.size sort8, .-sort8
