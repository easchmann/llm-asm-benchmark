	.text
	.globl bicg
	.type bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# %rdi=m, %rsi=n, %rdx=A, %rcx=s, %r8=q, %r9=p, 8(%rsp)=r
	
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	mov  %rdi, %r14    # r14 = m
	mov  %rsi, %r15    # r15 = n
	mov  %rdx, %r12    # r12 = A
	mov  %rcx, %rbx    # rbx = s
	mov  %r8,  %r13    # r13 = q
	mov  %r9,  %r10    # r10 = p
	mov  48(%rsp), %r11 # r11 = r (after 5 pushes, original 8(%rsp) is at 48(%rsp))
	
	# Zero out s[0..m-1]
	mov  %rbx, %rdi
	mov  %r14, %rcx
	rep stosq
	
	# Row loop
	mov  $0, %rsi          # i = 0
.row_loop:
	cmp  %r15, %rsi
	jge  .end_rows
	
	# A[i] pointer: &A[i*m + 0]
	mov  %rsi, %rcx
	imul %r14, %rcx        # rcx = i * m
	leal (%r12, %rcx, 8), %rdi  # rdi = &A[i][0]
	
	# r[i]
	movsd (%r11, %rsi, 8), %xmm3  # xmm3 = r[i]
	
	# Initialize dot product
	xorpd %xmm0, %xmm0     # xmm0 = 0.0 (dot product accumulator)
	
	# Column loop
	mov  %r14, %rcx    # j count
	mov  $0, %rdx      # byte offset j*8
	
.col_loop:
	test %rcx, %rcx
	jz   .col_done
	
	# Load A[i][j]
	movsd (%rdi, %rdx), %xmm1
	# Load p[j]
	movsd (%r10, %rdx), %xmm2
	# Load s[j]
	movsd (%rbx, %rdx), %xmm4
	
	# dot += A*p
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	# s[j] += r[i] * A[i][j]
	# xmm1 currently = A[i][j] * p[j] from the dot product multiplication
	# We need r[i] * A[i][j], so reload A[i][j]
	movsd (%rdi, %rdx), %xmm1   # xmm1 = A[i][j]
	mulsd %xmm3, %xmm1           # xmm1 = r[i] * A[i][j]
	addsd %xmm1, %xmm4
	movsd %xmm4, (%rbx, %rdx)
	
	add  $8, %rdx
	dec  %rcx
	jmp  .col_loop
	
.col_done:
	# Store q[i] = dot product
	movsd %xmm0, (%r13, %rsi, 8)
	
	# Next row
	inc  %rsi
	jmp  .row_loop

.end_rows:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
	.size bicg, .-bicg
	.section .note.GNU-stack, "", @progbits
