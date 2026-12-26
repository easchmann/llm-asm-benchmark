	.text
	.globl sort8
	.type sort8, @function
sort8:
	# void sort8(long n, long *a)
	# rdi = n, rsi = a
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %rbx        # n
	mov %rsi, %r12        # a

	# number of groups = n / 8
	mov %rbx, %r13
	shr $3, %r13          # r13 = n/8

	# if n/8 == 0, return
	test %r13, %r13
	je .done

	mov %r12, %r14        # current pointer to start of group
	mov $0, %r15          # group index

.sort_loop:
	# sort 8 longs starting at r14
	# We'll use a simple insertion-sort-like network or just do comparison-exchanges.
	# For 8 elements, we can use a sorting network with 19 comparators minimum for 8 inputs.
	# Actually, the optimal sorting network for 8 inputs uses 19 comparators.
	# Let's implement a simple approach: load 8 values, sort them, store back.
	# 
	# We'll load 8 values into registers, do a simple sorting network, then store.
	# 
	# Loading 8 values:
	movq 0(%r14), %rax    # a[0]
	movq 8(%r14), %rcx    # a[1]
	movq 16(%r14), %r8    # a[2]
	movq 24(%r14), %r9    # a[3]
	movq 32(%r14), %r10   # a[4]
	movq 40(%r14), %r11   # a[5]
	# We need two more registers. Let's use mmx or memory.
	# Actually, we have rax, rcx, r8, r9, r10, r11 = 6 registers.
	# We need 2 more. We can use memory or other registers.
	# Let me use different strategy: use SSE/AVX registers or just use more memory temporaries.
	# 
	# Alternative: use a simple comparison-based sort with memory.
	# For 8 elements, we can do insertion sort with 6*7/2 = 21 comparisons worst case, but it's in-place.
	# Or use a sorting network in registers.
	# 
	# Let me use 8 GPRs: rax, rcx, r8, r9, r10, r11, and we need 2 more.
	# We can use %rsi temporarily (but rsi is saved in r12), or use memory.
	# Let me use %rdx and %r15... no, r15 is the loop counter.
	# Let me save %rdx and use it, plus one more.
	# Actually, let me just use memory as scratch space since we're doing in-place.
	# 
	# Simpler approach: do insertion sort in place using memory.
	# For each position i from 1 to 7, insert a[i] into sorted prefix.

	# Insertion sort for 8 elements at r14
	# i = 1
	movq 8(%r14), %rax
	movq 8(%r14), %rcx    # temp = a[i]
	mov $1, %r8          # j = 0
.cmp1:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins1_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp1
.ins1_done:
	movq %rcx, 8(%r14,%r8,8)

	# i = 2
	movq 16(%r14), %rcx   # temp = a[i]
	mov $2, %r8           # j = 1
.cmp2:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins2_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp2
.ins2_done:
	movq %rcx, 8(%r14,%r8,8)

	# i = 3
	movq 24(%r14), %rcx   # temp = a[i]
	mov $3, %r8           # j = 2
.cmp3:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins3_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp3
.ins3_done:
	movq %rcx, 8(%r14,%r8,8)

	# i = 4
	movq 32(%r14), %rcx   # temp = a[i]
	mov $4, %r8           # j = 3
.cmp4:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins4_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp4
.ins4_done:
	movq %rcx, 8(%r14,%r8,8)

	# i = 5
	movq 40(%r14), %rcx   # temp = a[i]
	mov $5, %r8           # j = 4
.cmp5:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins5_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp5
.ins5_done:
	movq %rcx, 8(%r14,%r8,8)

	# i = 6
	movq 48(%r14), %rcx   # temp = a[i]
	mov $6, %r8           # j = 5
.cmp6:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins6_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp6
.ins6_done:
	movq %rcx, 8(%r14,%r8,8)

	# i = 7
	movq 56(%r14), %rcx   # temp = a[i]
	mov $7, %r8           # j = 6
.cmp7:
	movq 0(%r14,%r8,8), %r9
	cmp %rcx, %r9
	jle .ins7_done
	movq %r9, 8(%r14,%r8,8)
	dec %r8
	cmp $0, %r8
	jge .cmp7
.ins7_done:
	movq %rcx, 8(%r14,%r8,8)

	# Advance to next group
	addq $64, %r14
	inc %r15
	cmp %r13, %r15
	jne .sort_loop

.done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	.size sort8, .-sort8
