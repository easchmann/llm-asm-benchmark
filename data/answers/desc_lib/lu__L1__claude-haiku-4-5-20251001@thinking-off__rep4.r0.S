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
	
	mov %rdi, %r12
	mov %rsi, %r13
	mov %rdx, %r14
	xor %r15, %r15          # info = 0
	xor %rbx, %rbx          # k = 0
	
.k_loop:
	cmp %rbx, %r12
	jle .k_loop_end
	
	# Find pivot
	mov %rbx, %rcx          # i = k
	mov %rbx, %r8           # p = k
	xorpd %xmm0, %xmm0      # max_val = 0.0
	
.find_pivot_loop:
	cmp %r12, %rcx
	jge .find_pivot_end
	
	# Load A[i][k]
	mov %rcx, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13,%rax,8), %xmm1
	
	# Absolute value
	movq $0x7fffffffffffffff, %rax
	movq %rax, %xmm2
	andpd %xmm2, %xmm1
	
	comisd %xmm1, %xmm0
	jae .no_update_pivot
	
	movsd %xmm1, %xmm0
	mov %rcx, %r8
	
.no_update_pivot:
	inc %rcx
	jmp .find_pivot_loop
	
.find_pivot_end:
	mov %r8, (%r14,%rbx,8)
	
	# Load A[p][k]
	mov %r8, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13,%rax,8), %xmm1
	
	xorpd %xmm2, %xmm2
	comisd %xmm2, %xmm1
	je .zero_pivot
	
	# Swap rows if needed
	cmp %r8, %rbx
	je .no_swap
	
	mov %rbx, %rcx
.swap_loop:
	cmp %r12, %rcx
	jge .swap_end
	
	mov %rbx, %rax
	imul %r12, %rax
	add %rcx, %rax
	
	mov %r8, %r9
	imul %r12, %r9
	add %rcx, %r9
	
	movsd (%r13,%rax,8), %xmm0
	movsd (%r13,%r9,8), %xmm1
	movsd %xmm1, (%r13,%rax,8)
	movsd %xmm0, (%r13,%r9,8)
	
	inc %rcx
	jmp .swap_loop
	
.swap_end:
.no_swap:
	# Scale
	mov %rbx, %rcx
	inc %rcx
	
	mov %rbx, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13,%rax,8), %xmm0
	
.scale_loop:
	cmp %r12, %rcx
	jge .scale_end
	
	mov %rcx, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13,%rax,8), %xmm1
	divsd %xmm0, %xmm1
	movsd %xmm1, (%r13,%rax,8)
	
	inc %rcx
	jmp .scale_loop
	
.scale_end:
	jmp .matrix_update
	
.zero_pivot:
	cmp $0, %r15
	jne .matrix_update
	mov %rbx, %r15
	inc %r15
	
.matrix_update:
	mov %rbx, %rcx
	inc %rcx
	
.update_i_loop:
	cmp %r12, %rcx
	jge .update_i_end
	
	mov %rcx, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13,%rax,8), %xmm1
	
	mov %rbx, %r9
	inc %r9
	
.update_j_loop:
	cmp %r12, %r9
	jge .update_j_end
	
	mov %rcx, %rax
	imul %r12, %rax
	add %r9, %rax
	movsd (%r13,%rax,8), %xmm2
	
	mov %rbx, %r10
	imul %r12, %r10
	add %r9, %r10
	movsd (%r13,%r10,8), %xmm3
	
	mulsd %xmm1, %xmm3
	subsd %xmm3, %xmm2
	movsd %xmm2, (%r13,%rax,8)
	
	inc %r9
	jmp .update_j_loop
	
.update_j_end:
	inc %rcx
	jmp .update_i_loop
	
.update_i_end:
	inc %rbx
	jmp .k_loop
	
.k_loop_end:
	mov %r15, %rax
	
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
