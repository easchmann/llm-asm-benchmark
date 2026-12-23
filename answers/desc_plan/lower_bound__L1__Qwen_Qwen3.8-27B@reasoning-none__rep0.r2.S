	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# rsi = sorted
	# rdx = q
	# rcx = keys
	# r8  = idx

	# Save callee-saved registers we will modify
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12    # r12 = n
	movq    %rsi, %r13    # r13 = sorted base
	movq    %rdx, %r14    # r14 = q (counter)
	movq    %rcx, %r15    # r15 = keys pointer (iterator)
	movq    %r8,  %rbp    # rbp = idx pointer (iterator)

	# Check if q == 0 (though problem says q >= 1)
	testq   %r14, %r14
	je      .Lend

.Louter_loop:
	# Load key
	movq    (%r15), %rax   # rax = keys[t]
	addq    $8, %r15       # r15 += 8

	# Binary search: find smallest i such that sorted[i] >= rax
	# low = 0, high = n
	movq    $0, %rcx       # rcx = low
	movq    %r12, %rdx     # rdx = high = n

.Linner_loop:
	cmpq    %rdx, %rcx     # if low >= high, break
	jge     .Linner_done

	# mid = (low + high) / 2
	movq    %rcx, %r11
	addq    %rdx, %r11
	sarq    $1, %r11       # r11 = mid

	# val = sorted[mid]
	movq    (%r13, %r11, 8), %r10   # r10 = sorted[mid]

	# if sorted[mid] >= key, then high = mid
	# else low = mid + 1
	cmpq    %r10, %rax
	jge     .Lgo_left

	# sorted[mid] < key -> low = mid + 1
	addq    $1, %r11
	movq    %r11, %rcx
	jmp     .Linner_loop

.Lgo_left:
	# sorted[mid] >= key -> high = mid
	movq    %r11, %rdx
	jmp     .Linner_loop

.Linner_done:
	# Answer is in %rcx (low)
	movq    %rcx, (%rbp)
	addq    $8, %rbp       # rbp += 8

	# Next query
	decq    %r14
	jne     .Louter_loop

.Lend:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	ret
	.size lower_bound, .-lower_bound
