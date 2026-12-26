.globl lu

lu:
	# Arguments:
	# rdi = n
	# rsi = A (pointer to double array)
	# rdx = ipiv (pointer to long array)
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	mov %rdi, %r12         # r12 = n
	mov %rsi, %r13         # r13 = A
	mov %rdx, %r14         # r14 = ipiv
	xor %r15, %r15         # r15 = info = 0
	xor %rbx, %rbx         # rbx = k = 0
	
.k_loop:
	cmp %rbx, %r12
	jle .k_loop_end
	
	# Find pivot: find largest |A[i][k]| for i >= k
	mov %rbx, %rcx         # rcx = i = k
	mov %rbx, %r8          # r8 = p = k
	xorpd %xmm0, %xmm0     # xmm0 = max_val = 0.0
	
.find_pivot_loop:
	cmp %r12, %rcx
	jge .find_pivot_end
	
	# Load A[i][k]
	mov %rcx, %rax
	imul %r12, %rax        # rax = i * n
	add %rbx, %rax         # rax = i * n + k
	movsd (%r13,%rax,8), %xmm1   # xmm1 = A[i][k]
	
	# Absolute value
	movq $0x7fffffffffffffff, %rax
	movq %rax, %xmm2
	andpd %xmm2, %xmm1     # xmm1 = |A[i][k]|
	
	comisd %xmm1, %xmm0
	jae .no_update_pivot
	
	movsd %xmm1, %xmm0
	mov %rcx, %r8          # p = i
	
.no_update_pivot:
	inc %rcx
	jmp .find_pivot_loop
	
.find_pivot_end:
	mov %r8, (%r14,%rbx,8)  # ipiv[k] = p
	
	# Load A[p][k]
	mov %r8, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13,%rax,8), %xmm1  # xmm1 = A[p][k]
	
	xorpd %xmm2, %xmm2
	comisd %xmm2, %xmm1
	je .zero_pivot
	
	# Swap rows k and p if k != p
	cmp %r8, %rbx
	je .no_swap
	
	mov %rbx, %rcx         # rcx = j = 0
.swap_loop:
	cmp %r12, %rcx
	jge .swap_end
	
	# Calculate indices
	mov %rbx, %rax
	imul %r12, %rax
	add %rcx, %rax         # rax = k*n + j
	
	mov %r8, %r9
	imul %r12, %r9
	add %rcx, %r9          # r9 = p*n + j
	
	movsd (%r13,%rax,8), %xmm0
	movsd (%r13,%r9,8), %xmm1
	movsd %xmm1, (%r13,%rax,8)
	movsd %xmm0, (%r13,%r9,8)
	
	inc %rcx
	jmp .swap_loop
	
.swap_end:
.no_swap:
	# Scale: A[i][k] = A[i][k] / A[k][k] for i > k
	mov %rbx, %rcx
	inc %rcx                # rcx = k+1
	
	mov %rbx, %rax
	imul %r12, %rax
	add %rbx, %rax         # rax = k*n + k
	movsd (%r13,%rax,8), %xmm0  # xmm0 = A[k][k]
	
.scale_loop:
	cmp %r12, %rcx
	jge .scale_end
	
	mov %rcx, %rax
	imul %r12, %rax
	add %rbx, %rax         # rax = i*n + k
	movsd (%r13,%rax,8), %xmm1   # xmm1 = A[i][k]
	divsd %xmm0, %xmm1
	movsd %xmm1, (%r13,%rax,8)   # A[i][k] /= A[k][k]
	
	inc %rcx
	jmp .scale_loop
	
.scale_end:
	jmp .matrix_update
	
.zero_pivot:
	cmp $0, %r15
	jne .matrix_update
	mov %rbx, %r15
	inc %r15                # info = k+1
	
.matrix_update:
	# Update A[i][j] -= A[i][k] * A[k][j] for i > k, j > k
	mov %rbx, %rcx
	inc %rcx                # rcx = k+1 (row i loop variable)
	
.update_i_loop:
	cmp %r12, %rcx
	jge .update_i_end
	
	# Load A[i][k]
	mov %rcx, %rax
	imul %r12, %rax
	add %rbx, %rax         # rax = i*n + k
	movsd (%r13,%rax,8), %xmm0  # xmm0 = A[i][k]
	
	mov %rbx, %r9
	inc %r9                # r9 = k+1 (column j loop variable)
	
.update_j_loop:
	cmp %r12, %r9
	jge .update_j_end
	
	# Load A[i][j]
	mov %rcx, %rax
	imul %r12, %rax
	add %r9, %rax          # rax = i*n + j
	movsd (%r13,%rax,8), %xmm1  # xmm1 = A[i][j]
	
	# Load A[k][j]
	mov %rbx, %r10
	imul %r12, %r10
	add %r9, %r10          # r10 = k*n + j
	movsd (%r13,%r10,8), %xmm2   # xmm2 = A[k][j]
	
	# A[i][j] -= A[i][k] * A[k][j]
	mulsd %xmm0, %xmm2     # xmm2 = A[i][k] * A[k][j]
	subsd %xmm2, %xmm1     # xmm1 = A[i][j] - A[i][k] * A[k][j]
	movsd %xmm1, (%r13,%rax,8)   # store result
	
	inc %r9
	jmp .update_j_loop
	
.update_j_end:
	inc %rcx
	jmp .update_i_loop
	
.update_i_end:
	inc %rbx
	jmp .k_loop
	
.k_loop_end:
	mov %r15, %rax         # return info
	
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
