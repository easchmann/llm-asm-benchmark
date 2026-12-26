	.intel_syntax noprefix
	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Arguments:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# 8(%rbp) = y

	push rbp
	mov rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	push r15

	# Load y pointer from stack
	mov r10, [rbp+16]   # y

	xor r11, r11        # row index = 0

row_loop:
	cmp r11, rdi
	jge done

	# Compute row start and end
	mov rax, [rdx + r11*8]          # rowptr[i]
	mov rbx, [rdx + r11*8 + 8]      # rowptr[i+1]

	# Initialize y[i] = 0.0
	pxor xmm0, xmm0
	movsd [r10 + r11*8], xmm0

	cmp rax, rbx
	jge next_row    # empty row

	# Process row i
	mov r12, rax    # index into col/val
	vmovsd xmm1, [r10 + r11*8]   # accumulator

row_inner_loop:
	cmp r12, rbx
	jge end_row

	# Load column index
	mov r13, [rcx + r12*8]       # col[k]
	# Load value
	vmovsd xmm2, [r8 + r12*8]    # val[k]
	# Load x[col[k]]
	vmovsd xmm3, [r9 + r13*8]    # x[col[k]]
	# Multiply
	vmulsd xmm2, xmm2, xmm3
	# Add to accumulator
	vaddsd xmm1, xmm1, xmm2

	inc r12
	jmp row_inner_loop

end_row:
	vmovsd [r10 + r11*8], xmm1
	jmp next_row

next_row:
	inc r11
	jmp row_loop

done:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret
	.size spmv, .-spmv
