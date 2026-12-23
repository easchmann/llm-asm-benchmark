	.code64
	.text
	.globl sort8
	.type sort8, @function

sort8:
	mov r12, rsi
	mov r13, rdi
	shr $3, r13

.Loop:
	mov rax, [r12]
	mov rbx, [r12+8]
	mov rcx, [r12+16]
	mov rdx, [r12+24]
	mov r8,  [r12+32]
	mov r9,  [r12+40]
	mov r10, [r12+48]
	mov r11, [r12+56]

	# CE(0,1)
	cmp rax, rbx
	mov r14, rax
	cmovl rax, rbx
	cmovl rbx, r14

	# CE(2,3)
	cmp rcx, rdx
	mov r14, rcx
	cmovl rcx, rdx
	cmovl rdx, r14

	# CE(4,5)
	cmp r8, r9
	mov r14, r8
	cmovl r8, r9
	cmovl r9, r14

	# CE(6,7)
	cmp r10, r11
	mov r14, r10
	cmovl r10, r11
	cmovl r11, r14

	# CE(0,2)
	cmp rax, rcx
	mov r14, rax
	cmovl rax, rcx
	cmovl rcx, r14

	# CE(1,3)
	cmp rbx, rdx
	mov r14, rbx
	cmovl rbx, rdx
	cmovl rdx, r14

	# CE(4,6)
	cmp r8, r10
	mov r14, r8
	cmovl r8, r10
	cmovl r10, r14

	# CE(5,7)
	cmp r9, r11
	mov r14, r9
	cmovl r9, r11
	cmovl r11, r14

	# CE(1,2)
	cmp rbx, rcx
	mov r14, rbx
	cmovl rbx, rcx
	cmovl rcx, r14

	# CE(5,6)
	cmp r9, r10
	mov r14, r9
	cmovl r9, r10
	cmovl r10, r14

	# CE(0,4)
	cmp rax, r8
	mov r14, rax
	cmovl rax, r8
	cmovl r8, r14

	# CE(3,7)
	cmp rdx, r11
	mov r14, rdx
	cmovl rdx, r11
	cmovl r11, r14

	# CE(1,5)
	cmp rbx, r9
	mov r14, rbx
	cmovl rbx, r9
	cmovl r9, r14

	# CE(2,6)
	cmp rcx, r10
	mov r14, rcx
	cmovl rcx, r10
	cmovl r10, r14

	# CE(1,4)
	cmp rbx, r8
	mov r14, rbx
	cmovl rbx, r8
	cmovl r8, r14

	# CE(3,6)
	cmp rdx, r10
	mov r14, rdx
	cmovl rdx, r10
	cmovl r10, r14

	# CE(2,4)
	cmp rcx, r8
	mov r14, rcx
	cmovl rcx, r8
	cmovl r8, r14

	# CE(3,5)
	cmp rdx, r9
	mov r14, rdx
	cmovl rdx, r9
	cmovl r9, r14

	# CE(3,4)
	cmp rdx, r8
	mov r14, rdx
	cmovl rdx, r8
	cmovl r8, r14

	mov [r12],    rax
	mov [r12+8],  rbx
	mov [r12+16], rcx
	mov [r12+24], rdx
	mov [r12+32], r8
	mov [r12+40], r9
	mov [r12+48], r10
	mov [r12+56], r11

	add r12, $64
	dec r13
	jnz .Loop

	ret

	.size sort8, .-sort8
