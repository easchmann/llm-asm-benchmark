.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
	push %rbp
	mov %rsp, %rbp
	sub $32, %rsp
	push %rbx
	push %r12
	push %r13
	push %r14
	
	mov %rdi, %r12			# r12 = n
	mov %rsi, %r13			# r13 = q
	mov %rdx, %r14			# r14 = flat
	xor %rbx, %rbx			# rbx = i
	
.L_loop:
	cmp %rbx, %r12
	jle .L_done
	
	# Load pressures and velocities
	lea (%r13), %r8
	
	# P[i-1]
	mov %rbx, %rax
	add $1, %rax
	imul $56, %rax
	movsd 32(%r8,%rax), %xmm0	# P[i-1]
	
	# P[i+1]
	mov %rbx, %rax
	add $3, %rax
	imul $56, %rax
	movsd 32(%r8,%rax), %xmm1	# P[i+1]
	
	# d = |P[i+1] - P[i-1]|
	subsd %xmm0, %xmm1
	movsd %xmm1, -8(%rbp)
	andpd .L_sign_mask(%rip), %xmm1
	movsd %xmm1, -16(%rbp)		# save d
	
	# P[i-2]
	mov %rbx, %rax
	imul $56, %rax
	movsd 32(%r8,%rax), %xmm2	# P[i-2]
	
	# P[i+2]
	mov %rbx, %rax
	add $4, %rax
	imul $56, %rax
	movsd 32(%r8,%rax), %xmm3	# P[i+2]
	
	# |P[i+2] - P[i-2]|
	subsd %xmm2, %xmm3
	andpd .L_sign_mask(%rip), %xmm3
	movsd .L_1e99(%rip), %xmm4
	maxsd %xmm4, %xmm3
	
	# b = d / max(|P[i+2]-P[i-2]|, 1e-99)
	movsd -16(%rbp), %xmm5
	divsd %xmm3, %xmm5
	movsd %xmm5, -24(%rbp)		# save b
	
	# gamma[i]
	mov %rbx, %rax
	add $2, %rax
	imul $56, %rax
	movsd 40(%r8,%rax), %xmm6	# gamma[i]
	
	# P[i]
	movsd 32(%r8,%rax), %xmm7	# P[i]
	
	# z = d / (gamma * P[i])
	movsd -16(%rbp), %xmm0
	mulsd %xmm6, %xmm7
	divsd %xmm7, %xmm0
	movsd %xmm0, -32(%rbp)		# save z
	
	# v[i]
	mov %rbx, %rax
	add $2, %rax
	imul $56, %rax
	movsd 8(%r8,%rax), %xmm0	# v[i]
	
	# v[i+1]
	mov %rbx, %rax
	add $3, %rax
	imul $56, %rax
	movsd 8(%r8,%rax), %xmm1	# v[i+1]
	
	# Compare v[i+1] < v[i]
	cmpltsd %xmm0, %xmm1
	movmskpd %xmm1, %eax
	test $1, %eax
	jz .L_else
	
	# val1 = (0.85 - b) / 0.10, clamped to [0,1]
	movsd .L_0p85(%rip), %xmm0
	movsd -24(%rbp), %xmm1
	subsd %xmm1, %xmm0
	divsd .L_0p10(%rip), %xmm0
	xorpd %xmm2, %xmm2
	maxsd %xmm2, %xmm0
	movsd .L_1p0(%rip), %xmm2
	minsd %xmm2, %xmm0
	movsd %xmm0, -8(%rbp)		# save val1
	
	# val2 = (0.75 - z) / 0.50, capped at 1
	movsd .L_0p75(%rip), %xmm1
	movsd -32(%rbp), %xmm3
	subsd %xmm3, %xmm1
	divsd .L_0p50(%rip), %xmm1
	minsd %xmm2, %xmm1
	
	# max(val1, val2), capped at 1
	movsd -8(%rbp), %xmm0
	maxsd %xmm1, %xmm0
	minsd %xmm2, %xmm0
	jmp .L_store
	
.L_else:
	movsd .L_1p0(%rip), %xmm0
	
.L_store:
	movsd %xmm0, (%r14,%rbx,8)
	inc %rbx
	jmp .L_loop
	
.L_done:
	add $32, %rsp
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

.section .rodata
.L_sign_mask: .quad 0x7fffffffffffffff
.L_1e99: .double 1e-99
.L_0p85: .double 0.85
.L_0p10: .double 0.10
.L_0p75: .double 0.75
.L_0p50: .double 0.50
.L_1p0: .double 1.0
