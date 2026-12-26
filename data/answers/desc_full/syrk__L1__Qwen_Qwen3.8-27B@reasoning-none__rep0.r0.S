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

	# Process groups of 4
	mov %r9, %rdx
	shr $2, %rdx

.Ldot4:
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
	jnz .Ldot4

.Ldot_tail:
	mov %r9, %rdx
	and $3, %rdx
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
	addpd %xmm4, %xmm3
	addpd %xmm5, %xmm4
	# xmm2 = [e0, o0], xmm3 = [e1, o1], xmm4 = [e2, o2]
	# Hmm, this isn't right. Let me think.
	# Initially:
	# xmm2 = [a0,a1] (products for k=0,1 from first iteration, etc.)
	# Actually no. Let me trace:
	# First iteration of dot4:
	#   xmm2 += [A[i][0]*A[j][0], A[i][1]*A[j][1]]
	#   xmm3 += [A[i][2]*A[j][2], A[i][3]*A[j][3]]
	#   xmm4 += [A[i][4]*A[j][4], A[i][5]*A[j][5]]
	#   xmm5 += [A[i][6]*A[j][6], A[i][7]*A[j][7]]
	# Second iteration:
	#   xmm2 += [A[i][8]*A[j][8], A[i][9]*A[j][9]]
	#   etc.
	# So after all iterations:
	#   xmm2 = [sum of even-indexed products (0,8,16,...), sum of odd-indexed from first half (1,9,17,...)]
	#   This is getting complicated. The lanes don't correspond to simple parity.
	# 
	# Actually:
	#   xmm2 lane 0 = sum of A[i][k]*A[j][k] for k = 0, 8, 16, 24, ...
	#   xmm2 lane 1 = sum of A[i][k]*A[j][k] for k = 1, 9, 17, 25, ...
	#   xmm3 lane 0 = sum for k = 2, 10, 18, 26, ...
	#   xmm3 lane 1 = sum for k = 3, 11, 19, 27, ...
	#   etc.
	#
	# So after addpd %xmm3, %xmm2:
	#   xmm2 lane 0 = sum for k in {0,2,8,10,16,18,24,26,...}
	#   xmm2 lane 1 = sum for k in {1,3,9,11,17,19,25,27,...}
	#
	# This is a valid partial sum. I just need to sum all lanes at the end.
	
	# Let me just do:
	# xmm2 += xmm3, then xmm2 += xmm4, then xmm2 += xmm5
	addpd %xmm4, %xmm2
	addpd %xmm5, %xmm2
	# Now xmm2 lane 0 = sum of all products at positions where (k mod 8) in {0,2,4,6}
	# xmm2 lane 1 = sum of all products at positions where (k mod 8) in {1,3,5,7}
	
	# Horizontal sum: add lane 0 and lane 1
	mov %xmm2, %xmm3
	shufpd $1, %xmm3, %xmm3    # xmm3 = [lane1, lane0]
	addpd %xmm3, %xmm2          # xmm2 = [lane0+lane1, lane0+lane1]
	
	# Extract scalar result
	movsd %xmm2, %xmm6
	
	# Now C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] is at C + (i*n + j)*8
	mov %r12, %rbx
	imul %rax, %rbx             # rbx = i*n
	add %rcx, %rbx              # rbx = i*n + j
	leaq (%r14,%rbx,8), %rbx   # rbx = &C[i][j]
	
	movsd (%rbx), %xmm7
	mulpd %xmm1, %xmm7          # xmm7 = beta * C[i][j]
	mulpd %xmm6, %xmm6          # wait, I need alpha * dot
	# alpha is in xmm0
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
