	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	pushq %rbx
	pushq %rbp
	pushq %r12

	movq %rsi, %rbx               # rbx = sorted base
	leaq (%rsi,%rdi,8), %r12     # r12 = sorted_end (exclusive), never modified

	movq %rcx, %rax               # rax = keys
	movq %r8,  %rcx               # rcx = idx
	movq %rdx, %r8                # r8 = q

outer_loop:
	movq (%rax), %rdx            # rdx = current key
	movq %rbx, %r9               # r9 = lo (byte pointer)
	movq %r12, %rbp              # rbp = hi (byte pointer), reloaded each query

binary_search:
	cmpq %rbp, %r9               # if lo >= hi, done
	jge bs_done

	movq %rbp, %rdi
	subq %r9,  %rdi              # rdi = hi - lo (byte distance)
	shrq $4,   %rdi              # rdi = floor((hi-lo)/16)
	leaq (%r9,%rdi,8), %rdi      # rdi = mid = lo + 8*floor((hi-lo)/16)

	cmpq %rdx, (%rdi)            # flags for sorted[mid] - key
	jl lo_update                 # sorted[mid] < key -> lo = mid + 1

	movq %rdi, %rbp              # else hi = mid
	jmp binary_search

lo_update:
	leaq 8(%rdi), %r9            # lo = mid + 1
	jmp binary_search

bs_done:
	movq %r9, %rdi
	subq %rbx, %rdi              # byte offset
	shrq $3,   %rdi              # element index
	movq %rdi, (%rcx)            # idx[t] = lo

	addq $8, %rax                # next key
	addq $8, %rcx                # next idx slot
	decq %r8
	jnz outer_loop

	popq %r12
	popq %rbp
	popq %rbx
	ret

	.section .note.GNU-stack,"",@progbits
