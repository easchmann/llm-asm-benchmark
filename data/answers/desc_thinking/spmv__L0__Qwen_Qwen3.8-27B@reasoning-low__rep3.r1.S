	.globl spmv
	.type spmv, @function
	.size spmv, .-spmv

spmv:
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15

	# Save y pointer (7th argument, at original rsp+8, now at rsp+48)
	mov    48(%rsp), %r12

	# r13 = nrows
	mov    %rdi, %r13

	# r14 = i = 0
	xor    %r14, %r14

.outer:
	cmp    %r13, %r14
	jge    .done

	# k_start = rowptr[i]
	mov    (%rdx, %r14, 8), %r15
	# k_end = rowptr[i+1]
	mov    8(%rdx, %r14, 8), %rbx

	# count = k_end - k_start
	sub    %r15, %rbx

	# s = 0.0
	xorpd  %xmm0, %xmm0

	# Skip inner loop if row is empty
	test   %rbx, %rbx
	jz     .store

.inner:
	# r11 = col[k]
	mov    (%rcx, %r15, 8), %r11
	# r11 = col[k] * 8 (byte offset into x)
	shl    $3, %r11
	# xmm1 = x[col[k]]
	movsd  (%r9, %r11), %xmm1
	# xmm1 = val[k] * x[col[k]]
	mulsd  (%r8, %r15, 8), %xmm1
	# s += val[k] * x[col[k]]
	addsd  %xmm1, %xmm0

	inc    %r15
	dec    %rbx
	jnz    .inner

.store:
	# y[i] = s
	movsd  %xmm0, (%r12, %r14, 8)

	inc    %r14
	jmp    .outer

.done:
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	pop    %rbp
	ret
