	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	movq    %rdx, %r9           # r9 = q

.outer_loop:
	testq   %r9, %r9
	jle     .done

	movq    %rdi, %r11          # r11 = hi = n
	movq    (%rcx), %rax        # rax = key
	movq    $0, %r10            # r10 = lo

.inner_loop:
	cmpq    %r11, %r10
	jge     .store_result

	# mid = (lo + hi) / 2
	movq    %r10, %rdx          # rdx = lo
	addq    %r11, %rdx          # rdx = lo + hi
	shr     $1, %rdx            # rdx = mid

	# Compare key (rax) with sorted[mid]
	cmpq    %rax, (%rsi, %rdx, 8)  # Computes sorted[mid] - key
	jge     .set_hi             # If sorted[mid] >= key, hi = mid
	# Else: sorted[mid] < key, lo = mid + 1
	addq    $1, %r10            # lo = mid + 1
	jmp     .inner_loop

.set_hi:
	movq    %rdx, %r11         # hi = mid
	jmp     .inner_loop

.store_result:
	movq    %r10, (%r8)
	addq    $8, %rcx
	addq    $8, %r8
	decq    %r9
	jmp     .outer_loop

.done:
	ret

	.size lower_bound, .-lower_bound
