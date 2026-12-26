	.text
	.globl sort8
	.type sort8, @function
sort8:
	pushq %rbp
	movq %rsp, %rbp
	subq $64, %rsp

	# Arguments:
	# %rdi = n
	# %rsi = a (pointer to array)

	movq %rdi, -8(%rbp)   # n
	movq %rsi, -16(%rbp)  # a

	# Compute number of groups: n/8
	movq -8(%rbp), %rdi
	shr $3, %rdi           # %rdi = n/8

	# If n/8 == 0, return (though n is positive multiple of 8, so this shouldn't happen)
	cmpq $0, %rdi
	jle .Ldone

	movq -16(%rbp), %rax   # %rax = base pointer a

	# Load 8 longs into registers
	# We'll use a loop over groups

.Lloop:
	# For each group of 8, sort the 8 elements

	# Load 8 elements
	movq (%rax), %rcx      # a[0]
	movq 8(%rax), %rdx     # a[1]
	movq 16(%rax), %r8     # a[2]
	movq 24(%rax), %r9     # a[3]
	movq 32(%rax), %r10    # a[4]
	movq 40(%rax), %r11    # a[5]
	movq 48(%rax), %r12    # a[6]
	movq 56(%rax), %r13    # a[7]

	# Now sort these 8 values using a comparison-swap network
	# We'll use the Batcher's odd-even merge sort network for 8 elements
	# The network for 8 elements (0-7):
	# Comparator network:
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,2) (5,6)
	# (3,4)
	# (2,3) (4,5)
	# (2,4) (3,5)
	# (3,4)

	# We need a helper: compare and swap two registers.
	# cmp %reg1, %reg2 ; if reg1 > reg2, swap them
	# Actually, let's define: if (a > b), then swap a and b

	# (0,1): rcx, rdx
	cmpq %rdx, %rcx
	jle 1f
	movq %rcx, %tmp1
	movq %rdx, %rcx
	movq %tmp1, %rdx
1:
	# (2,3): r8, r9
	cmpq %r9, %r8
	jle 2f
	movq %r8, %tmp1
	movq %r9, %r8
	movq %tmp1, %r9
2:
	# (4,5): r10, r11
	cmpq %r11, %r10
	jle 3f
	movq %r10, %tmp1
	movq %r11, %r10
	movq %tmp1, %r11
3:
	# (6,7): r12, r13
	cmpq %r13, %r12
	jle 4f
	movq %r12, %tmp1
	movq %r13, %r12
	movq %tmp1, %r13
4:
	# (0,2): rcx, r8
	cmpq %r8, %rcx
	jle 5f
	movq %rcx, %tmp1
	movq %r8, %rcx
	movq %tmp1, %r8
5:
	# (1,3): rdx, r9
	cmpq %r9, %rdx
	jle 6f
	movq %rdx, %tmp1
	movq %r9, %rdx
	movq %tmp1, %r9
6:
	# (4,6): r10, r12
	cmpq %r12, %r10
	jle 7f
	movq %r10, %tmp1
	movq %r12, %r10
	movq %tmp1, %r12
7:
	# (5,7): r11, r13
	cmpq %r13, %r11
	jle 8f
	movq %r11, %tmp1
	movq %r13, %r11
	movq %tmp1, %r13
8:
	# (0,4): rcx, r10
	cmpq %r10, %rcx
	jle 9f
	movq %rcx, %tmp1
	movq %r10, %rcx
	movq %tmp1, %r10
9:
	# (1,5): rdx, r11
	cmpq %r11, %rdx
	jle 10f
	movq %rdx, %tmp1
	movq %r11, %rdx
	movq %tmp1, %r11
10:
	# (2,6): r8, r12
	cmpq %r12, %r8
	jle 11f
	movq %r8, %tmp1
	movq %r12, %r8
	movq %tmp1, %r12
11:
	# (3,7): r9, r13
	cmpq %r13, %r9
	jle 12f
	movq %r9, %tmp1
	movq %r13, %r9
	movq %tmp1, %r13
12:
	# (1,2): rdx, r8
	cmpq %r8, %rdx
	jle 13f
	movq %rdx, %tmp1
	movq %r8, %rdx
	movq %tmp1, %r8
13:
	# (5,6): r11, r12
	cmpq %r12, %r11
	jle 14f
	movq %r11, %tmp1
	movq %r12, %r11
	movq %tmp1, %r12
14:
	# (3,4): r9, r10
	cmpq %r10, %r9
	jle 15f
	movq %r9, %tmp1
	movq %r10, %r9
	movq %tmp1, %r10
15:
	# (2,3): r8, r9
	cmpq %r9, %r8
	jle 16f
	movq %r8, %tmp1
	movq %r9, %r8
	movq %tmp1, %r9
16:
	# (4,5): r10, r11
	cmpq %r11, %r10
	jle 17f
	movq %r10, %tmp1
	movq %r11, %r10
	movq %tmp1, %r11
17:
	# (2,4): r8, r10
	cmpq %r10, %r8
	jle 18f
	movq %r8, %tmp1
	movq %r10, %r8
	movq %tmp1, %r10
18:
	# (3,5): r9, r11
	cmpq %r11, %r9
	jle 19f
	movq %r9, %tmp1
	movq %r11, %r9
	movq %tmp1, %r11
19:
	# (3,4): r9, r10
	cmpq %r10, %r9
	jle 20f
	movq %r9, %tmp1
	movq %r10, %r9
	movq %tmp1, %r10
20:

	# Store back
	movq %rcx, (%rax)
	movq %rdx, 8(%rax)
	movq %r8, 16(%rax)
	movq %r9, 24(%rax)
	movq %r10, 32(%rax)
	movq %r11, 40(%rax)
	movq %r12, 48(%rax)
	movq %r13, 56(%rax)

	# Advance to next group
	addq $64, %rax
	decq %rdi
	jne .Lloop

.Ldone:
	addq $64, %rsp
	popq %rbp
	ret

	.section .bss
	.align 8
	.lcomm tmp1, 8, 8
