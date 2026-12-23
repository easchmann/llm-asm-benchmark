	.code64
	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15

	mov r12, rsi          # r12 = sorted
	mov r13, rcx          # r13 = keys
	mov r14, r8           # r14 = idx
	mov r15, rdi          # r15 = n
	mov rbp, rdx          # rbp = q

	xor rbx, rbx          # t = 0

.outer_loop:
	cmp rbx, rbp
	jge .done

	xor rdi, rdi          # lo = 0
	mov rsi, r15          # hi = n
	mov rax, [r13 + rbx*8]  # key = keys[t]

.inner_loop:
	cmp rdi, rsi          # lo < hi?
	jge .inner_done

	sub rdx, rdi          # rdx = hi - lo
	shr rdx, 1            # rdx = (hi - lo) / 2
	add rdx, rdi          # rdx = mid = lo + (hi - lo) / 2

	cmp rax, [r12 + rdx*8]  # sorted[mid] - key
	jl .go_lo             # if sorted[mid] < key

	mov rsi, rdx          # hi = mid
	jmp .inner_loop

.go_lo:
	inc rdx
	mov rdi, rdx          # lo = mid + 1
	jmp .inner_loop

.inner_done:
	mov [r14 + rbx*8], rdi  # idx[t] = lo
	inc rbx
	jmp .outer_loop

.done:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret
