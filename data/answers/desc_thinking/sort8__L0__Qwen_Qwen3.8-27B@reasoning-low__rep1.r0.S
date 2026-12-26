	.text
.globl sort8
.type sort8, @function

sort8:
	push rbx
	push r12

	# rcx = n / 8 (number of groups)
	mov rcx, rdi
	shr rcx, 3

.loop:
	# Load 8 elements
	mov rax, [rsi]
	mov rbx, [rsi+8]
	mov rdi, [rsi+16]
	mov rdx, [rsi+24]
	mov r8,  [rsi+32]
	mov r9,  [rsi+40]
	mov r10, [rsi+48]
	mov r11, [rsi+56]

	# --- Sorting network: 19 compare-exchanges ---
	# reg mapping: v[0]=rax, v[1]=rbx, v[2]=rdi, v[3]=rdx
	#               v[4]=r8,  v[5]=r9,  v[6]=r10, v[7]=r11

	# 1: (0,1)
	cmp rax, rbx
	mov r12, rax
	cmovg rax, rbx
	cmovg rbx, r12

	# 2: (2,3)
	cmp rdi, rdx
	mov r12, rdi
	cmovg rdi, rdx
	cmovg rdx, r12

	# 3: (4,5)
	cmp r8, r9
	mov r12, r8
	cmovg r8, r9
	cmovg r9, r12

	# 4: (6,7)
	cmp r10, r11
	mov r12, r10
	cmovg r10, r11
	cmovg r11, r12

	# 5: (0,2)
	cmp rax, rdi
	mov r12, rax
	cmovg rax, rdi
	cmovg rdi, r12

	# 6: (1,3)
	cmp rbx, rdx
	mov r12, rbx
	cmovg rbx, rdx
	cmovg rdx, r12

	# 7: (4,6)
	cmp r8, r10
	mov r12, r8
	cmovg r8, r10
	cmovg r10, r12

	# 8: (5,7)
	cmp r9, r11
	mov r12, r9
	cmovg r9, r11
	cmovg r11, r12

	# 9: (1,2)
	cmp rbx, rdi
	mov r12, rbx
	cmovg rbx, rdi
	cmovg rdi, r12

	# 10: (5,6)
	cmp r9, r10
	mov r12, r9
	cmovg r9, r10
	cmovg r10, r12

	# 11: (0,4)
	cmp rax, r8
	mov r12, rax
	cmovg rax, r8
	cmovg r8, r12

	# 12: (3,7)
	cmp rdx, r11
	mov r12, rdx
	cmovg rdx, r11
	cmovg r11, r12

	# 13: (1,5)
	cmp rbx, r9
	mov r12, rbx
	cmovg rbx, r9
	cmovg r9, r12

	# 14: (2,6)
	cmp rdi, r10
	mov r12, rdi
	cmovg rdi, r10
	cmovg r10, r12

	# 15: (1,4)
	cmp rbx, r8
	mov r12, rbx
	cmovg rbx, r8
	cmovg r8, r12

	# 16: (3,6)
	cmp rdx, r10
	mov r12, rdx
	cmovg rdx, r10
	cmovg r10, r12

	# 17: (2,4)
	cmp rdi, r8
	mov r12, rdi
	cmovg rdi, r8
	cmovg r8, r12

	# 18: (3,5)
	cmp rdx, r9
	mov r12, rdx
	cmovg rdx, r9
	cmovg r9, r12

	# 19: (3,4)
	cmp rdx, r8
	mov r12, rdx
	cmovg rdx, r8
	cmovg r8, r12

	# Store 8 elements
	mov [rsi], rax
	mov [rsi+8], rbx
	mov [rsi+16], rdi
	mov [rsi+24], rdx
	mov [rsi+32], r8
	mov [rsi+40], r9
	mov [rsi+48], r10
	mov [rsi+56], r11

	# Advance to next group
	add rsi, 64
	dec rcx
	jnz .loop

	pop r12
	pop rbx
	ret

.size sort8, . - sort8
	.section .note.GNU-stack,"",@progbits
