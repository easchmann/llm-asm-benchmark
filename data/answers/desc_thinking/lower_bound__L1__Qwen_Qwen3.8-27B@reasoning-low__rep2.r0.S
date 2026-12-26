	.globl lower_bound

lower_bound:
	push   rbx
	push   r12
	push   r13
	push   r14
	push   r15

	mov    r12, rdi          # r12 = n
	mov    r13, rsi          # r13 = sorted
	mov    r14, rcx          # r14 = keys (pointer, advancing)
	mov    r15, r8           # r15 = idx  (pointer, advancing)
	mov    rax, rdx          # rax = q (remaining queries)

.query_loop:
	test   rax, rax
	jz     .done

	mov    rbx, [r14]        # rbx = key = *keys

	# --- binary search: find smallest i in [0,n] with sorted[i] >= key ---
	xor    esi, esi          # lo = 0
	mov    rdi, r12          # hi = n

.search_loop:
	cmp    rsi, rdi          # lo < hi ?
	jge    .search_done

	# mid = lo + (hi - lo) / 2
	mov    rcx, rdi
	sub    rcx, rsi
	shr    rcx, 1
	add    rcx, rsi          # rcx = mid

	# compare sorted[mid] with key
	cmp    [r13 + rcx*8], rbx
	jge    .go_left          # sorted[mid] >= key  →  hi = mid

	lea    rsi, [rcx + 1]    # lo = mid + 1
	jmp    .search_loop

.go_left:
	mov    rdi, rcx          # hi = mid
	jmp    .search_loop

.search_done:
	mov    [r15], rsi        # *idx = lo

	add    r14, 8            # keys++
	add    r15, 8            # idx++
	dec    rax               # q--
	jmp    .query_loop

.done:
	pop    r15
	pop    r14
	pop    r13
	pop    r12
	pop    rbx
	ret
