	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V ABI:
	# %rdi = n
	# %rsi = sorted (const long *)
	# %rdx = q
	# %rcx = keys (const long *)
	# %r8  = idx (long *)

	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov  %rsi, %r12      # sorted base
	mov  %rcx, %r13      # keys base
	mov  %r8,  %r14      # idx base
	mov  %rdi, %r15      # n
	xor  %r11, %r11      # t = 0

.Louter:
	cmp  %rdx, %r11
	je   .Ldone

	# Load current query key
	mov  (%r13, %r11, 8), %r9   # key = keys[t]

	# Binary search: find smallest i such that sorted[i] >= key
	xor  %rbx, %rbx              # low  = 0
	mov  %r15, %r10              # high = n

.Linner:
	cmp  %r10, %rbx
	je   .Linner_done

	# mid = (low + high) >> 1
	mov  %rbx, %rax
	add  %r10, %rax
	shr  $1, %rax

	# Compare sorted[mid] with key (signed)
	mov  (%r12, %rax, 8), %rcx  # rcx = sorted[mid]
	cmp  %r9, %rcx              # computes sorted[mid] - key
	jge  .Lgo_left

	# sorted[mid] < key  =>  low = mid + 1
	lea  (%rax, $1), %rbx
	jmp  .Linner

.Lgo_left:
	# sorted[mid] >= key => high = mid
	mov  %rax, %r10
	jmp  .Linner

.Linner_done:
	# Store result: idx[t] = low
	mov  %rbx, (%r14, %r11, 8)

	inc  %r11
	jmp  .Louter

.Ldone:
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbx
	pop  %rbp
	ret

	.size lower_bound, .-lower_bound
