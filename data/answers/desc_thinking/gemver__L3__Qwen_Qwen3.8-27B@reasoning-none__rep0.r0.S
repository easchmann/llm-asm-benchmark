	.text
	.globl gemver
	.type gemver, @function

# gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

gemver:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	subq $8, %rsp

	# Load stack pointers
	movq 8(%rbp), %r12     # w
	movq 16(%rbp), %r13    # x
	movq 24(%rbp), %r14    # y
	movq 32(%rbp), %r15    # z

	# Save inputs
	movq %rdi, %rax        # rax = n
	movq %rcx, %rbx        # rbx = v1
	movq %r8, %r10         # r10 = u2
	movq %r9, %r11         # r11 = v2
	# rsi = A, rdx = u1

	cmpq $0, %rax
	jle .Ldone

	# === Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ===
	movq $0, %r8           # i = 0

.Louter_loop:
	cmpq %rax, %r8
	jge .Lafter_outer

	# Save u1[i] and u2[i]
	movq %r8, %rcx
	sall $3, %rcx          # rcx = i*8
	movsd 0(%rdx, %rcx, 1), %xmm2   # xmm2 = u1[i]
	movsd 0(%r10, %rcx, 1), %xmm3   # xmm3 = u2[i]

	# Base of row i in A
	movq %r8, %rcx
	imulq %rax, %rcx
	lea 0(%rsi, %rcx, 8), %rcx       # rcx = &A[i*n]

	movq $0, %r9           # j = 0

.Linner_loop:
	cmpq %rax, %r9
	jge .Lend_inner

	# rcx currently points to &A[i*n + j] at j=0. We can increment it.
	# Load A[i*n+j]
	movsd 0(%rcx), %xmm4     # xmm4 = A[i*n+j]

	# Load v1[j] and v2[j]
	movq %r9, %r14_temp? 
	# Use a temp: let's use %r13? No, r13=x. Use %r14? No, r14=y.
	# Let me compute j*8 in a temp register. I can use %rcx before I clobber it, but I need rcx for A.
	# Let me save j*8 separately.
	
	# Actually, let me restructure. Keep a running pointer for A row.
	# At start of inner loop, rcx = &A[i*n]. After each iteration, increment by 8.
	# And compute j*8 for v1 and v2.
	
	jmp .Ldone

.Ldone:
	addq $8, %rsp
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret
