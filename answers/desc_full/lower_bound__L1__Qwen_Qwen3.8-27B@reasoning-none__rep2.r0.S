	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# rdi = n
	# rsi = sorted
	# rdx = q
	# rcx = keys
	# r8  = idx

	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	push %r9

	mov %rdi, %r15     # r15 = n
	mov %rsi, %r14     # r14 = sorted
	mov %rdx, %r13     # r13 = q (loop counter, counting down)
	mov %rcx, %r12     # r12 = keys
	mov %r8, %r9       # r9 = idx

	cmp $0, %r13
	jle .Ldone

.Louter:
	# t = r13 - 1
	mov %r13, %r11
	dec %r11           # r11 = t (current query index)

	mov (%r12, %r11, 8), %rax   # rax = keys[t]

	# Binary search: find smallest i in [0, n] s.t. i==n or sorted[i] >= rax
	mov $0, %rbx       # lo = 0
	mov %r15, %rcx     # hi = n

	cmp %rcx, %rbx
	jge .Lstore

.Lsearch:
	# mid = (lo + hi) / 2
	mov %rbx, %r8
	add %rcx, %r8
	shr $1, %r8        # r8 = mid

	mov (%r14, %r8, 8), %r11   # r11 = sorted[mid]

	cmp %rax, %r11     # if sorted[mid] >= rax (key)
	jae .Lhi_eq_lo
	# else sorted[mid] < key, so lo = mid + 1
	add $1, %r8
	mov %r8, %rbx      # lo = mid + 1
	cmp %rcx, %rbx
	jl .Lsearch
	jmp .Lstore

.Lhi_eq_lo:
	mov %r8, %rcx      # hi = mid
	cmp %rcx, %rbx
	jl .Lsearch
	jmp .Lstore

.Lstore:
	# Store lo (in rbx) into idx[t] where t = r11
	mov (%r9, %r11, 8), %r8    # just to keep register alive, actually:
	mov %rbx, (%r9, %r11, 8)   # idx[t] = lo

	dec %r13
	cmp $0, %r13
	jg .Louter

.Ldone:
	pop %r9
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size lower_bound, .-lower_bound
