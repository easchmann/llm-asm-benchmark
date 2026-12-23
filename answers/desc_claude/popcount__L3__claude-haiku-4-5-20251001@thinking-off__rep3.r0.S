.globl popcount
popcount:
	# Arguments (System V calling convention):
	# rdi = n (number of elements)
	# rsi = a (pointer to unsigned long array)
	# rdx = counts (pointer to long array for output)
	
	# Handle edge case: n <= 0
	cmp $0, %rdi
	jle .done
	
	# We'll process elements one at a time since popcount is per-element
	xor %rax, %rax          # Initialize loop counter i = 0
	
.loop:
	cmp %rax, %rdi          # Check if i < n
	jle .done
	
	# Load a[i] into rcx
	mov (%rsi, %rax, 8), %rcx
	
	# Count the number of set bits in rcx using POPCNT instruction
	# popcnt is available on most modern x86-64 processors
	popcnt %rcx, %rcx
	
	# Store the count in counts[i]
	mov %rcx, (%rdx, %rax, 8)
	
	# Increment counter and continue
	inc %rax
	jmp .loop
	
.done:
	ret
