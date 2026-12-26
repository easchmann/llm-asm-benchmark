	.globl lower_bound

lower_bound:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12          # r12 = n
	movq    %rsi, %r13          # r13 = sorted
	movq    %rcx, %r14          # r14 = keys (pointer, advancing)
	movq    %r8,  %r15          # r15 = idx  (pointer, advancing)
	movq    %rdx, %rax          # rax = q (remaining queries)

.query_loop:
	testq   %rax, %rax
	jz      .done

	movq    (%r14), %rbx        # rbx = key = *keys

	# --- binary search: find smallest i in [0,n] with sorted[i] >= key ---
	xorq    %rsi, %rsi          # lo = 0
	movq    %r12, %rdi          # hi = n

.search_loop:
	cmpq    %rsi, %rdi          # hi - lo
	jle     .search_done        # if hi <= lo, exit (lo >= hi)

	# mid = lo + (hi - lo) / 2
	movq    %rdi, %rcx
	subq    %rsi, %rcx
	shrq    $1, %rcx
	addq    %rsi, %rcx          # rcx = mid

	# compare sorted[mid] with key
	cmpq    %rbx, 0(%r13, %rcx, 8)
	jge     .go_left            # sorted[mid] >= key -> hi = mid

	leaq    1(%rcx), %rsi       # lo = mid + 1
	jmp     .search_loop

.go_left:
	movq    %rcx, %rdi          # hi = mid
	jmp     .search_loop

.search_done:
	movq    %rsi, (%r15)        # *idx = lo

	addq    $8, %r14            # keys++
	addq    $8, %r15            # idx++
	decq    %rax                # q--
	jmp     .query_loop

.done:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret
