	.text
	.globl syrk
	.type syrk, @function

syrk:
	# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	sub $48, %rsp

	mov %rdi, %r12      # n
	mov %rsi, %r13      # m  
	mov %rdx, %r14      # C
	mov %rcx, %r15      # A
	# xmm0=alpha, xmm1=beta

	cmp $1, %r12
	jb .Ldone
	cmp $1, %r13
	jb .Ldone

	mov $0, %rax        # i

.Louter:
	cmp %r12, %rax
	jge .Ldone

	# r10 = A + i*m*8
	mov %r13, %rbx
	imul %rax, %rbx
	leaq (%r15,%rbx,8), %r10

	mov $0, %rcx        # j

.Linner:
	cmp %rax, %rcx
	jg .Lnext_i

	# r11 = A + j*m*8
	mov %r13, %rbx
	imul %rcx, %rbx
	leaq (%r15,%rbx,8), %r11

	# Compute dot product: sum_{k=0}^{m-1} A[i][k]*A[j][k]
	pxor %xmm2, %xmm2
	pxor %xmm3, %xmm3
	pxor %xmm4, %xmm4
	pxor %xmm5, %xmm5

	mov %r13, %r9
	mov %r10, %r8
	# r8 = A_i, r11 = A_j, r9 = m

	# Process groups of 8 doubles (2 groups of 4)
	mov %r9, %rdx
	shr $3, %rdx

.Ldot8:
	jz .Ldot_tail

	movupd (%r8), %xmm6
	movupd (%r11), %xmm7
	mulpd %xmm7, %xmm6
	addpd %xmm6, %xmm2

	movupd 16(%r8), %xmm6
	movupd 16(%r11), %xmm7
	mulpd %xmm7, %xmm6
	addpd %xmm6, %xmm3

	movupd 32(%r8), %xmm6
	movupd 32(%r11), %xmm7
	mulpd %xmm7, %xmm6
	addpd %xmm6, %xmm4

	movupd 48(%r8), %xmm6
	movupd 48(%r11), %xmm7
	mulpd %xmm7, %xmm6
	addpd %xmm6, %xmm5

	add $64, %r8
	add $64, %r11
	dec %rdx
	jnz .Ldot8

.Ldot_tail:
	mov %r9, %rdx
	and $7, %rdx
	jz .Ldot_sum

	mov $0, %r10        # offset in tail
.Ltail:
	movsd (%r8,%r10,1), %xmm6
	movsd (%r11,%r10,1), %xmm7
	mulpd %xmm7, %xmm6
	addpd %xmm6, %xmm2
	add $8, %r10
	dec %rdx
	jnz .Ltail

.Ldot_sum:
	# Sum xmm2..xmm5
	addpd %xmm3, %xmm2
	addpd %xmm4, %xmm2
	addpd %xmm5, %xmm2
	# Now xmm2 lane 0 = sum of products at even k positions
	#      xmm2 lane 1 = sum of products at odd k positions
	
	# Horizontal sum: add lane 0 and lane 1
	mov %xmm2, %xmm3
	shufpd $1, %xmm3, %xmm3    # xmm3 = [lane1, lane0]
	addpd %xmm3, %xmm2          # xmm2 = [lane0+lane1, lane0+lane1]
	
	# Extract scalar result (low 64 bits)
	movq %xmm2, %xmm6
	
	# Now C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] is at C + (i*n + j)*8
	mov %r12, %rbx
	imul %rax, %rbx             # rbx = i*n
	add %rcx, %rbx              # rbx = i*n + j
	leaq (%r14,%rbx,8), %rbx   # rbx = &C[i][j]
	
	movsd (%rbx), %xmm7
	mulpd %xmm1, %xmm7          # xmm7 = beta * C[i][j]
	mulpd %xmm0, %xmm6          # xmm6 = alpha * dot
	addpd %xmm6, %xmm7          # xmm7 = beta*C[i][j] + alpha*dot
	movsd %xmm7, (%rbx)

	inc %rcx
	jmp .Linner

.Lnext_i:
	inc %rax
	jmp .Louter

.Ldone:
	add $48, %rsp
	pop %r11
	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.section .note.GNU-stack,"",@progbits
