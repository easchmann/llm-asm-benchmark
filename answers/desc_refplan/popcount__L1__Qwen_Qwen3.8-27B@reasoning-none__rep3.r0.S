	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts
	# Load the magic constants into r8, r9, r10, r11
	movabs $0x5555555555555555, %r8
	movabs $0x3333333333333333, %r9
	movabs $0x0F0F0F0F0F0F0F0F, %r10
	movabs $0x0101010101010101, %r11

.Lloop:
	cmp $0, %rdi
	je .Ldone
	mov (%rsi), %rax            # load a[i]
	# Step 1: 2-bit counts
	# v = v - ((v >> 1) & 0x5555...)
	mov %rax, %rcx
	shr $1, %rcx
	and %r8, %rcx
	sub %rcx, %rax

	# Step 2: 4-bit counts
	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
	mov %rax, %rcx
	and %r9, %rax
	shr $2, %rcx
	and %r9, %rcx
	add %rcx, %rax

	# Step 3: 8-bit counts
	# v = (v + (v >> 4)) & 0x0F0F...
	mov %rax, %rcx
	shr $4, %rcx
	add %rcx, %rax
	and %r10, %rax

	# Step 4: sum all bytes
	# v = (v * 0x0101...) >> 56
	imul %r11, %rax
	shr $56, %rax

	mov %rax, (%rdx)           # store counts[i]
	add $8, %rsi
	add $8, %rdx
	dec %rdi
	jmp .Lloop

.Ldone:
	ret
	.size popcount, .-popcount
