	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	movq    %rdx, %r11          # r11 = q

.outer_loop:
	testq   %r11, %r11
	jle     .done

	movq    (%rcx), %r10        # r10 = key
	movq    $0, %r12            # r12 = lo
	movq    %rdi, %rax          # rax = hi

.inner_loop:
	cmpq    %rax, %r12
	jge     .store_result

	# mid = (lo + hi) / 2
	movq    %r12, %r9           # r9 = lo
	addq    %rax, %r9           # r9 = lo + hi
	shr     $1, %r9             # r9 = mid

	# sorted[mid] >= key?
	movq    (%rsi, %r9, 8), %r13  # r13 = sorted[mid]
	cmpq    %r10, %r13
	jge     .hi_mid
	# sorted[mid] < key, so lo = mid + 1
	addq    $1, %r12
	jmp     .inner_loop

.hi_mid:
	movq    %r9, %rax           # hi = mid
	jmp     .inner_loop

.store_result:
	movq    %r12, (%r8)
	addq    $8, %rcx
	addq    $8, %r8
	decq    %r11
	jmp     .outer_loop

.done:
	ret

	.size lower_bound, .-lower_bound
