	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Arguments (System V x86-64):
	#   %rdi = n
	#   %rsi = a (const unsigned long *)
	#   %rdx = counts (long *)
	#
	# For each element:
	#   v = a[i]
	#   count the set bits in v
	#   counts[i] = count

	# Save the frame pointer
	push %rbp
	mov %rsp, %rbp

	# %rcx = n (loop counter)
	mov %rdi, %rcx

.L_outer:
	cmp $0, %rcx
	je .L_end

	# Load current element: v = a[i]
	mov (%rsi), %rax

	# Count set bits in %rax
	mov $0, %rbx  # count = 0

.L_inner:
	test %rax, %rax
	je .L_store_result

	# v &= v - 1
	# Save v in %rdi, compute v-1 in %rdi, then AND into %rax
	mov %rax, %rdi
	dec %rdi
	and %rdi, %rax

	inc %rbx
	jmp .L_inner

.L_store_result:
	mov %rbx, (%rdx)  # counts[i] = count

	# Advance to next element
	add $8, %rsi
	add $8, %rdx
	dec %rcx
	jmp .L_outer

.L_end:
	# Restore frame pointer and return
	pop %rbp
	ret

	.size popcount, .-popcount
