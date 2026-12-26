	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

	# outer loop over keys
.loop_test:
	cmp $0, %rdx
	je .done

	# load current key into r10
	movq (%rcx), %r10

	# binary search
	# lo = 0, hi = n
	movq $0, %r11            # r11 = lo
	movq %rdi, %rax          # rax = hi (n)

.search:
	cmpq %rax, %r11
	jae .found               # if lo >= hi, done

	# mid = (lo + hi) >> 1
	movq %r11, %r9
	addq %rax, %r9
	shrq $1, %r9             # r9 = mid

	# compare sorted[mid] with key
	movq (%rsi, %r9, 8), %r12
	cmpq %r10, %r12
	jge .go_high             # if sorted[mid] >= key, hi = mid
	# else sorted[mid] < key, lo = mid + 1
	leaq 1(%r9), %r11
	jmp .search

.go_high:
	movq %r9, %rax           # hi = mid
	jmp .search

.found:
	# store lo into idx
	movq %r11, (%r8)

	# advance pointers and decrement count
	addq $8, %rcx
	addq $8, %r8
	decq %rdx

	jmp .loop_test

.done:
	ret

	.size lower_bound, .-lower_bound
