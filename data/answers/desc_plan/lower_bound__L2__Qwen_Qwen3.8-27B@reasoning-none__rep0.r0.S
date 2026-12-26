	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov rbp, rsp

	# Save arguments to callee-saved registers
	mov r12, rdi      # r12 = n
	mov r13, rsi      # r13 = sorted
	mov r14, rdx      # r14 = q
	mov r15, rcx      # r15 = keys
	mov rbx, r8       # rbx = idx

	# Outer loop: for t = 0 to q-1
	mov rdx, 0        # rdx = t (outer loop counter)

outer_loop:
	cmp rdx, r14
	jge done

	# Load current key: rsi = keys[t]
	mov rsi, [r15 + 8*rdx]

	# Binary search initialization
	mov rax, 0        # low = 0
	mov rdi, r12      # high = n

bin_search_loop:
	cmp rax, rdi
	jge bin_search_end

	# mid = low + (high - low) / 2
	mov rcx, rdi
	sub rcx, rax
	shr rcx, 1
	add rcx, rax

	# Load sorted[mid]
	mov r8, [r13 + 8*rcx]

	# Compare sorted[mid] with key
	# If sorted[mid] < key, then low = mid + 1
	# Else (sorted[mid] >= key), then high = mid
	cmp r8, rsi
	jl bin_search_right

	# high = mid
	mov rdi, rcx
	jmp bin_search_loop

bin_search_right:
	# low = mid + 1
	mov rax, rcx
	inc rax
	jmp bin_search_loop

bin_search_end:
	# idx[t] = low
	mov [rbx + 8*rdx], rax

	# Next query
	inc rdx
	jmp outer_loop

done:
	leave
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret

	.size lower_bound, .-lower_bound
