	.code64
	.text
	.globl sort8
	.type sort8, @function

sort8:
	mov r12, rsi
	mov r13, rdi
	shr r13, 3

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
	mov r14, rbx
	cmovge r14, rax
	cmovg  rax, rbx
	mov rbx, r14

	# CE(2,3)
	cmp rcx, rdx
	mov r14, rdx
	cmovge r14, rcx
	cmovg  rcx, rdx
	mov rdx, r14

	# CE(4,5)
	cmp r8, r9
	mov r14, r9
	cmovge r14, r8
	cmovg  r8, r9
	mov r9, r14

	# CE(6,7)
	cmp r10, r11
	mov r14, r11
	cmovge r14, r10
	cmovg  r10, r11
	mov r11, r14

	# CE(0,2)
	cmp rax, rcx
	mov r14, rcx
	cmovge r14, rax
	cmovg  rax, rcx
	mov rcx, r14

	# CE(1,3)
	cmp rbx, rdx
	mov r14, rdx
	cmovge r14, rbx
	cmovg  rbx, rdx
	mov rdx, r14

	# CE(4,6)
	cmp r8, r10
	mov r14, r10
	cmovge r14, r8
	cmovg  r8, r10
	mov r10, r14

	# CE(5,7)
	cmp r9, r11
	mov r14, r11
	cmovge r14, r9
	cmovg  r9, r11
	mov r11, r14

	# CE(1,2)
	cmp rbx, rcx
	mov r14, rcx
	cmovge r14, rbx
	cmovg  rbx, rcx
	mov rcx, r14

	# CE(5,6)
	cmp r9, r10
	mov r14, r10
	cmovge r14, r9
	cmovg  r9, r10
	mov r10, r14

	# CE(0,4)
	cmp rax, r8
	mov r14, r8
	cmovge r14, rax
	cmovg  rax, r8
	mov r8, r14

	# CE(3,7)
	cmp rdx, r11
	mov r14, r11
	cmovge r14, rdx
	cmovg  rdx, r11
	mov r11, r14

	# CE(1,5)
	cmp rbx, r9
	mov r14, r9
	cmovge r14, rbx
	cmovg  rbx, r9
	mov r9, r14

	# CE(2,6)
	cmp rcx, r10
	mov r14, r10
	cmovge r14, rcx
	cmovg  rcx, r10
	mov r10, r14

	# CE(1,4)
	cmp rbx, r8
	mov r14, r8
	cmovge r14, rbx
	cmovg  rbx, r8
	mov r8, r14

	# CE(3,6)
	cmp rdx, r10
	mov r14, r10
	cmovge r14, rdx
	cmovg  rdx, r10
	mov r10, r14

	# CE(2,4)
	cmp rcx, r8
	mov r14, r8
	cmovge r14, rcx
	cmovg  rcx, r8
	mov r8, r14

	# CE(3,5)
	cmp rdx, r9
	mov r14, r9
	cmovge r14, rdx
	cmovg  rdx, r9
	mov r9, r14

	# CE(3,4)
	cmp rdx, r8
	mov r14, r8
	cmovge r14, rdx
	cmovg  rdx, r8
	mov r8, r14

	mov [r12],    rax
	mov [r12+8],  rbx
	mov [r12+16], rcx
	mov [r12+24], rdx
	mov [r12+32], r8
	mov [r12+40], r9
	mov [r12+48], r10
	mov [r12+56], r11

	add r12, 64
	dec r13
	jnz .Loop

	ret

	.size sort8, .-sort8
