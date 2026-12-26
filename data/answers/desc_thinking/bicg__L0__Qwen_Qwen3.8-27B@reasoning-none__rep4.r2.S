	.text
	.globl bicg
	.p2align 4

bicg:
	# Args (System V ABI x86-64):
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

	# Save callee-saved registers and set up stack for r
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	push %r10
	push %r9          # save r (7th arg) on stack so we can access it safely

	# Load args into callee-saved / scratch registers
	mov %rdi, %rbx       # rbx = m
	mov %rsi, %r12       # r12 = n
	mov %rdx, %r13       # r13 = A
	mov %rcx, %r14       # r14 = s
	mov %r8,  %r15       # r15 = q
	mov %r9,  %r11       # r11 = p (saved on stack, now in r11)
	mov 56(%rsp), %r10   # r10 = r (after 7 pushes: 8 bytes each = 56 bytes offset)

	# Zero out s[0..m-1]
	xorpd %xmm0, %xmm0
	movq %rbx, %rcx
.Lzero_s:
	cmpq $0, %rcx
	jle .Lzero_s_done
	lea (%r14,%rcx,8), %rdx
	movsd %xmm0, (%rdx)
	decq %rcx
	jmp .Lzero_s
.Lzero_s_done:

	# Outer loop: i = 0 to n-1
	movq $0, %rcx        # i = 0
.Louter:
	cmpq %r12, %rcx
	jae .Lfinish

	# q[i] = 0.0
	lea (%r15,%rcx,8), %rax
	movsd %xmm0, (%rax)
	movsd (%rax), %xmm1   # xmm1 = q[i] accumulator = 0.0

	# r_i = r[i]
	lea (%r10,%rcx,8), %rax
	movsd (%rax), %xmm2   # xmm2 = r[i]

	# A_row = A + i * m
	movq %rcx, %r8
	imulq %rbx, %r8
	lea (%r13,%r8,8), %r8   # r8 = pointer to A[i*m]

	# Inner loop: j = 0 to m-1
	movq $0, %rdx          # j = 0
.Linner:
	cmpq %rbx, %rdx
	jae .Linner_done

	# a = A[i*m + j] = A_row[j]
	lea (%r8,%rdx,8), %rax
	movsd (%rax), %xmm3    # xmm3 = A[i*m+j]

	# s[j] += r_i * a
	movsd %xmm2, %xmm4     # xmm4 = r_i
	mulsd %xmm3, %xmm4     # xmm4 = r_i * a
	lea (%r14,%rdx,8), %r8
	movsd (%r8), %xmm5     # xmm5 = s[j]
	addsd %xmm4, %xmm5     # xmm5 = s[j] + r_i * a
	movsd %xmm5, (%r8)    # s[j] = xmm5

	# q_acc += a * p[j]
	lea (%r11,%rdx,8), %r8
	movsd (%r8), %xmm5     # xmm5 = p[j]
	mulsd %xmm3, %xmm5     # xmm5 = a * p[j]
	addsd %xmm5, %xmm1     # q_acc += a * p[j]

	incq %rdx
	jmp .Linner
.Linner_done:

	# Store q[i] = q_acc
	lea (%r15,%rcx,8), %rax
	movsd %xmm1, (%rax)

	incq %rcx
	jmp .Louter
.Lfinish:

	# Restore callee-saved registers
	popq %r9
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
