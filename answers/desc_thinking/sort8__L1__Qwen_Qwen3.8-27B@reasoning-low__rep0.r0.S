	.globl sort8
	.text

sort8:
	push rbx
	push r8
	push r9
	push r10
	push r11
	push r12
	push r13
	push r14
	push r15

	mov rcx, rdi
	shr rcx, 3			; rcx = n / 8
	mov rbx, rsi			; rbx = pointer to current group

.loop:
	; Load 8 elements
	mov r8,  [rbx]
	mov r9,  [rbx+8]
	mov r10, [rbx+16]
	mov r11, [rbx+24]
	mov r12, [rbx+32]
	mov r13, [rbx+40]
	mov r14, [rbx+48]
	mov r15, [rbx+56]

	; === Bitonic sort of 8 elements ===
	; Phase 1a: Sort positions 0-3 ascending
	cmp r8, r10			; (0,2)
	cmovl rax, r8
	cmovl r8, r10
	cmovl r10, rax
	cmp r9, r11			; (1,3)
	cmovl rax, r9
	cmovl r9, r11
	cmovl r11, rax
	cmp r8, r9			; (0,1)
	cmovl rax, r8
	cmovl r8, r9
	cmovl r9, rax
	cmp r10, r11		; (2,3)
	cmovl rax, r10
	cmovl r10, r11
	cmovl r11, rax
	cmp r9, r10			; (1,2)
	cmovl rax, r9
	cmovl r9, r10
	cmovl r10, rax

	; Phase 1b: Sort positions 4-7 descending
	cmp r12, r14		; (4,6)
	cmovg rax, r12
	cmovg r12, r14
	cmovg r14, rax
	cmp r13, r15		; (5,7)
	cmovg rax, r13
	cmovg r13, r15
	cmovg r15, rax
	cmp r12, r13		; (4,5)
	cmovg rax, r12
	cmovg r12, r13
	cmovg r13, rax
	cmp r14, r15		; (6,7)
	cmovg rax, r14
	cmovg r14, r15
	cmovg r15, rax
	cmp r13, r14		; (5,6)
	cmovg rax, r13
	cmovg r13, r14
	cmovg r14, rax

	; Phase 2: Bitonic merge (min in lower half, max in upper half)
	cmp r8, r12			; (0,4)
	cmovl rax, r8
	cmovl r8, r12
	cmovl r12, rax
	cmp r9, r13			; (1,5)
	cmovl rax, r9
	cmovl r9, r13
	cmovl r13, rax
	cmp r10, r14		; (2,6)
	cmovl rax, r10
	cmovl r10, r14
	cmovl r14, rax
	cmp r11, r15		; (3,7)
	cmovl rax, r11
	cmovl r11, r15
	cmovl r15, rax

	cmp r8, r10			; (0,2)
	cmovl rax, r8
	cmovl r8, r10
	cmovl r10, rax
	cmp r9, r11			; (1,3)
	cmovl rax, r9
	cmovl r9, r11
	cmovl r11, rax
	cmp r12, r14		; (4,6)
	cmovl rax, r12
	cmovl r12, r14
	cmovl r14, rax
	cmp r13, r15		; (5,7)
	cmovl rax, r13
	cmovl r13, r15
	cmovl r15, rax

	cmp r8, r9			; (0,1)
	cmovl rax, r8
	cmovl r8, r9
	cmovl r9, rax
	cmp r10, r11		; (2,3)
	cmovl rax, r10
	cmovl r10, r11
	cmovl r11, rax
	cmp r12, r13		; (4,5)
	cmovl rax, r12
	cmovl r12, r13
	cmovl r13, rax
	cmp r14, r15		; (6,7)
	cmovl rax, r14
	cmovl r14, r15
	cmovl r15, rax

	; Store 8 sorted elements
	mov [rbx],    r8
	mov [rbx+8],  r9
	mov [rbx+16], r10
	mov [rbx+24], r11
	mov [rbx+32], r12
	mov [rbx+40], r13
	mov [rbx+48], r14
	mov [rbx+56], r15

	add rbx, 64
	dec rcx
	jnz .loop

	pop r15
	pop r14
	pop r13
	pop r12
	pop r11
	pop r10
	pop r9
	pop r8
	pop rbx
	ret
