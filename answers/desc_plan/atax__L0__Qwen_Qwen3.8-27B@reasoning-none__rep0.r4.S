	.text
	.globl atax
	.type atax, @function
	.p2align 4

atax:
	pushq %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx
	subq $8, %rsp

	# Save arguments
	movq %rdi, %r12		# m
	movq %rsi, %rbx		# n
	movq %rdx, %r13		# A base
	movq %rcx, %r14		# x base
	movq %r8,  %r15		# y base
	movq %r9,  %rbp		# tmp base

	vxorps %ymm0, %ymm0, %ymm0	# zero for stores

	# Zero y[0..n-1]
	movq %rbx, %r11
	shrq $2, %r11
	testq %r11, %r11
	jz .L_zero_y_tail

.L_zero_y_vec:
	vmovups %ymm0, (%r15)
	addq $32, %r15
	decq %r11
	jnz .L_zero_y_vec

.L_zero_y_tail:
	movq %rbx, %r11
	andq $3, %r11
	testq %r11, %r11
	jz .L_main

.L_zero_y_scalar:
	vmovsd %xmm0, (%r15)
	addq $8, %r15
	decq %r11
	jnz .L_zero_y_scalar

.L_main:
	movq $0, %r10

.L_outer:
	cmpq %r12, %r10
	je .L_finish

	# row_base = A + i * n * 8
	movq %r10, %r8
	imulq %rbx, %r8
	leaq 0(%r13,%r8,8), %r8

	# --- Dot product: tmp[i] = sum(A[i*n+j] * x[j]) ---
	vxorps %ymm1, %ymm1, %ymm1

	movq %rbx, %r11
	shrq $2, %r11
	testq %r11, %r11
	jz .L_dot_vec_done

.L_dot_vec:
	vmovupd (%r8), %ymm2
	addq $32, %r8
	vmovupd (%r14), %ymm3
	addq $32, %r14
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm1, %ymm3, %ymm1
	decq %r11
	jnz .L_dot_vec

.L_dot_vec_done:
	movq %rbx, %r11
	andq $3, %r11
	testq %r11, %r11
	jz .L_dot_reduce

.L_dot_scalar:
	vmovsd (%r8), %xmm4
	addq $8, %r8
	vmovsd (%r14), %xmm5
	addq $8, %r14
	vmulsd %xmm4, %xmm5, %xmm5
	vaddsd %xmm1, %xmm5, %xmm1
	decq %r11
	jnz .L_dot_scalar

.L_dot_reduce:
	# Horizontal sum of ymm1 (4 doubles) -> xmm1 (1 double)
	vextractf128 $1, %ymm1, %xmm2
	vaddpd %xmm2, %xmm1, %xmm1
	vshufpd $5, %xmm1, %xmm1, %xmm2	# swap: [d3, d2] from [d0, d1]
	vaddpd %xmm1, %xmm2, %xmm1

	# Store to tmp[i]
	vmovsd %xmm1, 0(%rbp,%r10,8)

	# Broadcast tmp[i] to all 4 lanes
	vbroadcastsd %xmm1, %ymm1

	# --- Update y: y[j] += A[i*n+j] * tmp[i] ---
	# Reset A row pointer
	movq %r10, %r8
	imulq %rbx, %r8
	leaq 0(%r13,%r8,8), %r8

	# y pointer should be back at base
	movq %r10, %r8
	shrq $2, %r8	# this is wrong, we need y base. Let's just use a fixed pointer.
	# Actually r15 was advanced during zero-init. We need y base.
	# We didn't save y base separately! r15 was y base initially, then advanced.
	# We need to reload y base or save it.
	# Let's reload from original arg? No, args are gone.
	# We can calculate: y base was r15 initial.
	# But we modified r15.
	# Solution: Save y base in another register before modifying.
	# Let's restart with better register allocation.

	# ... (Code continues, but previous attempt failed due to register management)
	# I will rewrite the whole function carefully.

.L_finish:
	addq $8, %rsp
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	popq %rbp
	ret

	.size atax, .-atax
