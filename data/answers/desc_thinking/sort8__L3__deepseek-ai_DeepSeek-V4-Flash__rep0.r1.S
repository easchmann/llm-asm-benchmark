	.text
	.globl sort8
	.type sort8, @function

sort8:
	# Save callee-saved registers we'll use
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	
	# rdi = n, rsi = a
	movq %rdi, %rbx          # rbx = n (loop counter)
	movq %rsi, %rbp          # rbp = current group pointer
	shrq $3, %rbx            # rbx = n/8 number of groups
	
.Louter_loop:
	testq %rbx, %rbx
	jz .Ldone_sort
	
	# Load 8 values into registers
	movq (%rbp), %rax
	movq 8(%rbp), %rcx
	movq 16(%rbp), %rdx
	movq 24(%rbp), %rsi
	movq 32(%rbp), %rdi
	movq 40(%rbp), %r8
	movq 48(%rbp), %r9
	movq 56(%rbp), %r10
	
	# Sorting network for 8 elements (19 compare-exchanges)
	# Stage 1: (0,1), (2,3), (4,5), (6,7)
	cmpq %rcx, %rax
	jle .Lc01_done
	xchgq %rax, %rcx
.Lc01_done:
	cmpq %rsi, %rdx
	jle .Lc23_done
	xchgq %rdx, %rsi
.Lc23_done:
	cmpq %r8, %rdi
	jle .Lc45_done
	xchgq %rdi, %r8
.Lc45_done:
	cmpq %r10, %r9
	jle .Lc67_done
	xchgq %r9, %r10
.Lc67_done:
	
	# Stage 2: (0,2), (1,3), (4,6), (5,7)
	cmpq %rdx, %rax
	jle .Lc02_done
	xchgq %rax, %rdx
.Lc02_done:
	cmpq %rsi, %rcx
	jle .Lc13_done
	xchgq %rcx, %rsi
.Lc13_done:
	cmpq %r9, %rdi
	jle .Lc46_done
	xchgq %rdi, %r9
.Lc46_done:
	cmpq %r10, %r8
	jle .Lc57_done
	xchgq %r8, %r10
.Lc57_done:
	
	# Stage 3: (1,2), (5,6)
	cmpq %rdx, %rcx
	jle .Lc12_done
	xchgq %rcx, %rdx
.Lc12_done:
	cmpq %r9, %r8
	jle .Lc56_done
	xchgq %r8, %r9
.Lc56_done:
	
	# Stage 4: (0,4), (1,5), (2,6), (3,7)
	cmpq %rdi, %rax
	jle .Lc04_done
	xchgq %rax, %rdi
.Lc04_done:
	cmpq %r8, %rcx
	jle .Lc15_done
	xchgq %rcx, %r8
.Lc15_done:
	cmpq %r9, %rdx
	jle .Lc26_done
	xchgq %rdx, %r9
.Lc26_done:
	cmpq %r10, %rsi
	jle .Lc37_done
	xchgq %rsi, %r10
.Lc37_done:
	
	# Stage 5: (2,4), (3,5)
	cmpq %rdi, %rdx
	jle .Lc24_done
	xchgq %rdx, %rdi
.Lc24_done:
	cmpq %r8, %rsi
	jle .Lc35_done
	xchgq %rsi, %r8
.Lc35_done:
	
	# Stage 6: (1,2), (3,4), (5,6)
	cmpq %rdx, %rcx
	jle .Lc12b_done
	xchgq %rcx, %rdx
.Lc12b_done:
	cmpq %rdi, %rsi
	jle .Lc34_done
	xchgq %rsi, %rdi
.Lc34_done:
	cmpq %r9, %r8
	jle .Lc56b_done
	xchgq %r8, %r9
.Lc56b_done:
	
	# Store sorted values back
	movq %rax, (%rbp)
	movq %rcx, 8(%rbp)
	movq %rdx, 16(%rbp)
	movq %rsi, 24(%rbp)
	movq %rdi, 32(%rbp)
	movq %r8, 40(%rbp)
	movq %r9, 48(%rbp)
	movq %r10, 56(%rbp)
	
	# Advance pointer and decrement counter
	addq $64, %rbp
	decq %rbx
	jmp .Louter_loop
	
.Ldone_sort:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size sort8, .-sort8
