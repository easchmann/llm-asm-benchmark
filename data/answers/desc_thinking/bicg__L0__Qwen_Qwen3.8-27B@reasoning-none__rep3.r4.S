	.globl bicg
	.type bicg, @function
bicg:
	# System V x86-64 calling convention
	# rdi = m
	# rsi = n
	# rdx = A (const double *)
	# rcx = s (double *)
	# r8  = q (double *)
	# r9  = p (const double *)
	# [rsp+8] = r (const double *)

	# Save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $8, %rsp

	# Save r11
	push %r11

	# orig_rsp = rsp + 64 (7 pushes * 8 = 56, plus 8 from sub)
	# Actually: push rbp, rbx, r12, r13, r14, r15 = 6 pushes = 48 bytes
	# sub rsp, 8 = 8 bytes
	# push r11 = 8 bytes
	# Total from orig_rsp: 48 + 8 + 8 = 64
	# So orig_rsp = rsp + 64
	# 7th argument (r) is at orig_rsp + 8 = rsp + 72

	movq %rdi, %r12          # r12 = m
	movq %rsi, %r13          # r13 = n
	movq %rdx, %r14          # r14 = A
	movq %rcx, %r15          # r15 = s
	movq %r8, %rbp           # rbp = q
	movq %r9, %rbx           # rbx = p
	movq 72(%rsp), %r11      # r11 = r

	# Zero out s[0..m-1]
	movq %r12, %rcx          # rcx = m (counter)
	testq %rcx, %rcx
	jle .s_zero_done

	xorps %xmm0, %xmm0

.zero_loop:
	testq %rcx, %rcx
	jle .s_zero_done
	movq %xmm0, (%r15)
	addq $8, %r15
	decq %rcx
	jmp .zero_loop

.s_zero_done:

	# Main loop: for i = 0 to n-1
	xorq %rsi, %rsi          # rsi = i

.main_loop_start:
	cmpq %r13, %rsi
	jge .done

	# q[i] = 0.0
	xorps %xmm0, %xmm0
	movsd %xmm0, (%rbp,%rsi,8)

	# Load r[i]
	movsd (%r11,%rsi,8), %xmm5

	# Compute pointer to A[i*m]
	movq %rsi, %rdi
	imulq %r12, %rdi         # rdi = i * m
	shlq $3, %rdi            # rdi = i * m * 8
	leaq (%r14,%rdi), %rdi  # rdi = &A[i*m]

	# Inner loop: for j = 0 to m-1
	xorq %rcx, %rcx          # rcx = j

.inner_loop_start:
	cmpq %r12, %rcx
	jge .inner_done

	# Load A[i*m + j]
	movsd (%rdi,%rcx,8), %xmm0

	# s[j] += r[i] * A[i*m + j]
	movsd (%r15,%rcx,8), %xmm1
	mulsd %xmm5, %xmm0      # xmm0 = A[i*m+j] * r[i]
	addsd %xmm0, %xmm1
	movsd %xmm1, (%r15,%rcx,8)

	# q[i] += A[i*m + j] * p[j]
	movsd (%rbx,%rcx,8), %xmm2
	mulsd %xmm2, %xmm0      # xmm0 = A[i*m+j] * p[j]
	movsd (%rbp,%rsi,8), %xmm3
	addsd %xmm0, %xmm3
	movsd %xmm3, (%rbp,%rsi,8)

	incl %rcx
	jmp .inner_loop_start

.inner_done:
	incl %rsi
	jmp .main_loop_start

.done:
	# Epilogue
	popq %r11
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size bicg, .-bicg
