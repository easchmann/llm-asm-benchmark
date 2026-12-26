	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments (System V):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = B
	# xmm0 = alpha

	pushq %rbx
	pushq %r12
	pushq %r13

	# r11 = m
	movq %rdi, %r11
	# r12 = n & -4
	movq %rsi, %r12
	andq $-4, %r12

	# alpha in ymm1 (broadcasted)
	vbroadcastsd %xmm0, %ymm1

	# r13 = i (row index)
	movq $0, %r13

.Lrow_loop:
	cmpq %r11, %r13
	jge .Ldone

	# r8 = &B[i] = B + 8*n*i
	movq %r13, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	leaq (%rcx,%rax), %r8

	# k loop: k from i+1 to m-1
	movq %r13, %r10
	addq $1, %r10

.Lk_loop:
	cmpq %r11, %r10
	jge .Lk_done

	# r9 = &B[k] = B + 8*n*k
	movq %r10, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	leaq (%rcx,%rax), %r9

	# rax = &A[k][i] = A + 8*(k*m + i)
	movq %r10, %rax
	imulq %r11, %rax
	addq %r13, %rax
	shlq $3, %rax
	leaq (%rdx,%rax), %rax

	# Load and broadcast A[k][i]
	vmovsd (%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# Vector part for j < n, step 4
	movq $0, %rbx

.Lj_vec:
	cmpq %r12, %rbx
	jge .Lj_scalar

	# Load B[k][j..j+3] and B[i][j..j+3]
	vmovupd (%r9,%rbx,8), %ymm3
	vmovupd (%r8,%rbx,8), %ymm4

	# ymm4 += ymm2 * ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%r8,%rbx,8)

	addq $4, %rbx
	jmp .Lj_vec

.Lj_scalar:
	cmpq %rsi, %rbx
	jge .Lk_next_k

	# Load B[k][j] and B[i][j]
	vmovsd (%r9,%rbx,8), %xmm3
	vmovsd (%r8,%rbx,8), %xmm4

	# xmm4 += A[k][i] * B[k][j]
	vmulsd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, (%r8,%rbx,8)

	addq $1, %rbx
	jmp .Lj_scalar

.Lk_next_k:
	addq $1, %r10
	jmp .Lk_loop

.Lk_done:
	# Scale row i by alpha
	movq $0, %rbx

.Lscale_vec:
	cmpq %r12, %rbx
	jge .Lscale_scalar

	vmovupd (%r8,%rbx,8), %ymm3
	vmulpd %ymm1, %ymm3, %ymm3
	vmovupd %ymm3, (%r8,%rbx,8)

	addq $4, %rbx
	jmp .Lscale_vec

.Lscale_scalar:
	cmpq %rsi, %rbx
	jge .Lrow_next_i

	vmovsd (%r8,%rbx,8), %xmm3
	vmulsd %xmm1, %xmm3, %xmm3
	vmovsd %xmm3, (%r8,%rbx,8)

	addq $1, %rbx
	jmp .Lscale_scalar

.Lrow_next_i:
	addq $1, %r13
	jmp .Lrow_loop

.Ldone:
	vzeroupper
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size trmm, .-trmm
