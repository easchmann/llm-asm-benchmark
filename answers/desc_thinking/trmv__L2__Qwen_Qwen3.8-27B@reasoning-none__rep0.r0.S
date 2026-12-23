	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %rax

	movq %rdi, %rbx		# n
	movq %rsi, %r12		# L
	movq %rdx, %r13		# x
	movq %rcx, %r14		# y

	movq $0, %r15		# i = 0

.L_outer:
	cmpq %rbx, %r15
	jge .L_done

	# row_ptr = L + i * n
	movq %rbx, %rax
	imulq %r15, %rax
	addq %r12, %rax		# rax = &L[i][0]

	# sum = L[i][0] * x[0]
	movsd 0(%r13), %xmm0		# x[0]
	movsd (%rax), %xmm1		# L[i][0]
	mulsd %xmm0, %xmm1
	movapd %xmm1, %xmm2		# xmm2 = running sum

	movq $1, %r11			# j = 1

.L_inner:
	cmpq %r15, %r11
	jge .L_store

	# L[i][j] is at &L[i][0] + j*8. We need to reload the row base or keep it.
	# Let's save row base in r14? No, r14 is y. Use r12 is L base.
	# Recompute: offset = (i*n + j) * 8 from L base, or row_base + j*8.
	# We had rax = &L[i][0], but rax was used. Let me use r14 temporarily? No.
	# Let me store row_base in a register. I'll use %r10.
	# Actually, I don't have r10 saved. Let me add it.

	# Hmm, I only saved specific registers. Let me restructure to save r10 too,
	# or compute the address differently.
	
	# Alternative: compute L[i][j] = L + (i*n + j)*8
	# i*n is computable, j*8 is easy.
	# But i*n each iteration is wasteful. Let me keep row_base.
	
	# I'll just restructure the loop to keep row_base in a register I've saved.
	# I didn't save r10. Let me just compute it fresh each inner iteration using
	# the fact that we can compute i*n once per outer iteration.
	
	# For simplicity and correctness, let me compute the address as:
	# addr = L + i*n + j
	# = L + i*n + j
	# I'll compute i*n*j offset... actually:
	# L[i][j] address = r12 + (r15 * rbx + r11) * 8
	# This is a bit expensive but correct.
	
	# Better: keep row_base in a register. I'll use %r10 but need to save it.
	# Since I'm already saving several registers, let me just be careful.
	
	# For now, let me compute: movq %r15, %rax; imulq %rbx, %rax; addq %r11, %rax; shlq $3, %rax; addq %r12, %rax
	# That gives L + (i*n + j)*8. Correct.
	
	movq %r15, %rax
	imulq %rbx, %rax
	addq %r11, %rax
	shlq $3, %rax
	addq %r12, %rax		# rax = &L[i][j]

	movq %r11, %rax
	shlq $3, %rax
	addq %r13, %rax		# rax = &x[j]  -- wait, I just overwrote rax.
	
	# I need two addresses. Let me use r11 for one.
	
	# OK let me do this properly with explicit addressing:
	
	# Load x[j]:
	movq %r11, %rax
	shlq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm0		# xmm0 = x[j]
	
	# Load L[i][j]:
	movq %r15, %rax
	imulq %rbx, %rax
	addq %r11, %rax
	shlq $3, %rax
	addq %r12, %rax
	movsd (%rax), %xmm1		# xmm1 = L[i][j]
	
	mulsd %xmm0, %xmm1
	addsd %xmm2, %xmm1		# xmm1 = sum + L[i][j]*x[j]
	movapd %xmm1, %xmm2		# update sum
	
	incq %r11
	jmp .L_inner

.L_store:
	movapd %xmm2, %xmm0
	movq %r15, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)		# y[i] = sum

	incq %r15
	jmp .L_outer

.L_done:
	popq %rax
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size trmv, .-trmv
