	.globl histogram
	.type histogram, @function

histogram:
	push r12
	push r13
	push r14
	push r15

	mov r12, rdi      # r12 = n
	mov r13, rsi      # r13 = data
	mov r14, rdx      # r14 = nbins
	mov r15, rcx      # r15 = hist

	# --- Zero out hist (nbins longs) ---
	xor rax, rax
	mov rdi, r15
	mov rcx, r14
	rep stosq

	# --- Split n into main (multiple of 4) + remainder ---
	mov rax, r12
	and rax, 3         # rax = n % 4
	sub r12, rax       # r12 = n - (n % 4)
	shr r12, 2        # r12 = number of 4-element groups

	# --- Main loop: unroll by 4 ---
.loop4:
	test r12, r12
	jz .tail_start

	mov r8,  [r13]
	incq [r15 + r8*8]
	mov r9,  [r13 + 8]
	incq [r15 + r9*8]
	mov r10, [r13 + 16]
	incq [r15 + r10*8]
	mov r11, [r13 + 24]
	incq [r15 + r11*8]

	add r13, 32
	dec r12
	jmp .loop4

	# --- Tail: process remaining 0-3 elements ---
.tail_start:
.tail_loop:
	test rax, rax
	jz .done
	mov r8, [r13]
	incq [r15 + r8*8]
	add r13, 8
	dec rax
	jmp .tail_loop

.done:
	pop r15
	pop r14
	pop r13
	pop r12
	ret

	.size histogram, .-histogram
