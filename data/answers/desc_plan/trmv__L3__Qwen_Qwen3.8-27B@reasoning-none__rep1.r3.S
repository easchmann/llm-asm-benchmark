	.text
	.globl trmv
	.type trmv, @function

trmv:
	# Save callee-saved registers
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	# Load arguments
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = L
	movq %rdx, %r14   # r14 = x
	movq %rcx, %r15   # r15 = y

	# Loop counter
	movq $0, %r11     # r11 = i (0 to n-1)

.Louter:
	cmpq %r12, %r11
	je .Ldone

	# Compute row offset: i * n * 8 bytes
	movq %r11, %rax
	imulq %r12, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %r13_row  # r13_row = pointer to L[i][0]
	
	# However, we can't have a local label like that in AT&T inline.
	# Let's use a temporary register.
	# Recompute cleanly:
	movq %r11, %rax
	imulq %r12, %rax
	shlq $3, %rax
	addq %rsi, %rax     # rax = &L[i][0] (using original rsi)
	
	# Wait, rsi was overwritten? No, we saved L to r13.
	# Let's stick to r13 for L base.
	movq %r11, %rax
	imulq %r12, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %r9   # r9 = &L[i][0]

	# Length of the row segment is i+1
	leaq 1(, %r11, 1), %rcx  # rcx = i + 1

	# Compute q = rcx >> 2, rem = rcx & 3
	movq %rcx, %rdx
	shrq $2, %rdx            # rdx = q
	movq %rcx, %r10
	andq $3, %r10            # r10 = rem

	# Initialize AVX accumulator
	vxorpd %ymm0, %ymm0, %ymm0

	# Pointers for inner loop
	movq %r9, %rsi           # rsi = current L pointer
	movq %r14, %r11_x       # Can't use r11_x. Let's use a different register.
	# We used r11 for i. Let's use r10 for rem, rdx for q.
	# We need a register for x pointer in inner loop.
	# Let's use r14 as x base, and a temp reg for current x pos.
	# We have rax, rbx?, rcx, rdx, rsi, rdi?, r8, r9, r10, r11, r12, r13, r14, r15.
	# r12, r13, r14, r15 are saved.
	# r11 is i.
	# r8, r9, r10 are free.
	# rsi, rdi, rax, rbx, rcx, rdx are caller-saved (or used as temps).
	# Let's use r10 for x_ptr_temp? No, r10 is rem.
	# Let's use r8 for x_ptr_temp.

	movq %r14, %r8          # r8 = current x pointer

.Lavx_loop:
	cmpq $0, %rdx
	je .Lrem_start

	vmovupd (%rsi), %ymm1
	vmovupd (%r8), %ymm2
	vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2

	addq $32, %rsi
	addq $32, %r8
	decq %rdx
	jmp .Lavx_loop

.Lrem_start:
	# Process remainder (0-3 elements)
	# Use scalar accumulation in xmm3
	vxorpd %xmm3, %xmm3, %xmm3

	# r10 holds rem
	# We need a counter. Let's use rdx as counter for rem.
	movq $0, %rdx

.Lrem_loop:
	cmpq %r10, %rdx
	jge .Lhsum_start

	vmovsd (%rsi), %xmm1
	vmovsd (%r8), %xmm2
	vmulsd %xmm1, %xmm2, %xmm4
	vaddsd %xmm4, %xmm3, %xmm3

	addq $8, %rsi
	addq $8, %r8
	incq %rdx
	jmp .Lrem_loop

.Lhsum_start:
	# Horizontal sum of ymm0 + xmm3
	# ymm0 = [a, b, c, d]
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm0, %xmm1, %xmm1
	vshufpd $1, %xmm1, %xmm1, %xmm2
	vaddsd %xmm1, %xmm2, %xmm2  # xmm2 = a+b+c+d
	vaddsd %xmm3, %xmm2, %xmm2  # add remainder

	# Store to y[i]
	# y = r15, i = r11
	vmovsd %xmm2, 0(%r15, %r11, 8)

	# Next iteration
	incq %r11
	jmp .Louter

.Ldone:
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack, "", @progbits
