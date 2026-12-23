.globl popcount
popcount:
	xor %rcx, %rcx
	
.Lloop:
	cmp %rcx, %rdi
	jge .Ldone
	
	mov (%rsi, %rcx, 8), %rax
	popcnt %rax, %rax
	mov %rax, (%rdx, %rcx, 8)
	
	inc %rcx
	jmp .Lloop
	
.Ldone:
	ret
