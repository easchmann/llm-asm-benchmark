	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V AMD64):
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	# Save callee-saved registers we will use
	push   %rbp
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r10
	push   %r11

	# r12 = sorted (base of sorted array)
	# r13 = keys (base of keys array)
	# r14 = idx (base of idx array)
	# r15 = n
	mov    %rsi, %r12
	mov    %rcx, %r13
	mov    %r8,  %r14
	mov    %rdi, %r15

	# If q is 0 or n is 0, just return (though problem says n,q >= 1)
	cmp    $0, %rdx
	je     .Ldone
	cmp    $0, %r15
	je     .Ldone

	# t = 0
	mov    $0, %rcx        # t

.Louter_loop:
	cmp    %rdx, %rcx
	jge    .Ldone

	# Load keys[t] into rax
	# keys is at r13, t is rcx
	mov    (%r13,%rcx,8), %rax
	mov    %rax, %r11       # r11 = q = keys[t]

	# Binary search: lo = 0, hi = n
	mov    $0, %rbx          # lo
	mov    %r15, %r10        # hi = n

.Linner_loop:
	cmp    %r10, %rbx
	jge    .Linner_done      # lo >= hi

	# mid = lo + (hi - lo) / 2
	mov    %r10, %r9
	sub    %rbx, %r9
	sar    $1, %r9
	add    %rbx, %r9         # r9 = mid

	# sorted[mid]
	mov    (%r12,%r9,8), %r9

	# if sorted[mid] < q then lo = mid + 1 else hi = mid
	cmp    %r11, %r9
	jl     .Lgo_lo
	mov    %r9, %r10         # hi = mid
	jmp    .Linner_loop

.Lgo_lo:
	add    $1, %r9           # mid + 1
	mov    %r9, %rbx         # lo = mid + 1
	jmp    .Linner_loop

.Linner_done:
	# idx[t] = lo
	mov    %rbx, (%r14,%rcx,8)

	# t++
	add    $1, %rcx
	jmp    .Louter_loop

.Ldone:
	pop    %r11
	pop    %r10
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbp
	ret

	.size lower_bound, .-lower_bound
