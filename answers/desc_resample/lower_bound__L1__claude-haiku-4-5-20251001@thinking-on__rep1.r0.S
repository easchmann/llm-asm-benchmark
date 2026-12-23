.globl lower_bound
lower_bound:
	pushq %rbx
	pushq %r12
	
	xorq %r9, %r9			# r9 = query index t
	
query_loop:
	cmpq %rdx, %r9			# if t >= q, done
	jge done
	
	movq (%rcx,%r9,8), %r10	# r10 = keys[t]
	
	# Binary search for lower bound
	xorq %r11, %r11			# r11 = lo = 0
	movq %rdi, %r12			# r12 = hi = n
	
binary_loop:
	cmpq %r12, %r11			# if lo >= hi, done
	jge binary_done
	
	# mid = (lo + hi) / 2
	movq %r11, %rax
	addq %r12, %rax
	shrq $1, %rax			# rax = mid
	
	# Load sorted[mid]
	movq (%rsi,%rax,8), %rbx	# rbx = sorted[mid]
	
	# Compare sorted[mid] with keys[t]
	cmpq %r10, %rbx			
	jl search_lo_inc			# if sorted[mid] < keys[t]
	
	# sorted[mid] >= keys[t]
	movq %rax, %r12			# hi = mid
	jmp binary_loop
	
search_lo_inc:
	leaq 1(%rax), %r11		# lo = mid + 1
	jmp binary_loop
	
binary_done:
	movq %r11, (%r8,%r9,8)	# idx[t] = lo
	
	incq %r9				# t++
	jmp query_loop
	
done:
	popq %r12
	popq %rbx
	ret
