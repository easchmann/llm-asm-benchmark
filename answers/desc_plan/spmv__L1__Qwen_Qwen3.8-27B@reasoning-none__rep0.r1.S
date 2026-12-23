	.section .text
	.globl spmv
	.type spmv, @function

spmv:
	# Prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments:
	# %rdi: nrows
	# %rsi: ncols
	# %rdx: rowptr
	# %rcx: col
	# %r8:  val
	# %r9:  x
	# 7th arg (y) is on the stack.
	# Stack layout after pushes:
	# [rbp+8] = rbx
	# [rbp+16] = r12
	# [rbp+24] = r13
	# [rbp+32] = r14
	# [rbp+40] = r15
	# [rbp+48] = y (7th arg)
	
	movq 48(%rbp), %r11   # %r11 = y

	# Save input pointers to callee-saved registers
	movq %rdx, %r12    # %r12 = rowptr
	movq %rcx, %r13    # %r13 = col
	movq %r8,  %r14    # %r14 = val
	movq %r9,  %r15    # %r15 = x

	# Outer loop: i = 0 to nrows-1
	# Use %rbx as loop counter i
	movq $0, %rbx      # i = 0

	cmpq %rdi, %rbx
	jge .Lfunc_end     # if i >= nrows, done

.Louter_loop:
	# i is in %rbx
	# Load rowptr[i] and rowptr[i+1]
	movq (%r12, %rbx, 8), %rax    # start_idx = rowptr[i]
	movq 8(%r12, %rbx, 8), %rcx  # end_idx = rowptr[i+1]

	# Initialize accumulator to 0
	vxorpd %ymm0, %ymm0, %ymm0   # %ymm0 = 0.0

	# Check if row is empty
	cmpq %rax, %rcx
	je .Lrow_done

	# Set up pointers for inner loop
	leaq (%r13, %rax, 8), %rsi  # %rsi = col + start_idx
	leaq (%r14, %rax, 8), %rdx  # %rdx = val + start_idx
	# %r15 is base x pointer

	# Count = end_idx - start_idx
	subq %rax, %rcx             # %rcx = count

.Linner_loop_vec:
	# Process 4 at a time if count >= 4
	cmpq $4, %rcx
	jb .Linner_loop_scalar_entry

	# Vector step: process 4 elements
	vmovupd (%rsi), %ymm1       # Load 4 col indices (64-bit integers)
	vmovupd (%rdx), %ymm2       # Load 4 val doubles
	vgatherqpd %ymm3, (%r15), %ymm1  # Gather x values: x[col[k]] for k=0..3
	vmulpd %ymm2, %ymm3, %ymm4   # val * x
	vaddpd %ymm0, %ymm4, %ymm0   # Accumulate
	
	# Update pointers and count
	addq $32, %rsi
	addq $32, %rdx
	subq $4, %rcx
	
	jmp .Linner_loop_vec

.Linner_loop_scalar_entry:
	cmpq $0, %rcx
	je .Lrow_done

.Linner_loop_scalar:
	movq (%rsi), %rax           # col[k]
	vmovsd (%r15, %rax, 8), %xmm1  # x[col[k]]
	vmovsd (%rdx), %xmm2          # val[k]
	vmulpd %xmm1, %xmm2, %xmm3    # val * x
	vaddpd %xmm0, %xmm3, %xmm0    # Accumulate (lower 128 bits of ymm0)
	
	addq $8, %rsi
	addq $8, %rdx
	subq $1, %rcx
	
	cmpq $0, %rcx
	jne .Linner_loop_scalar

.Lrow_done:
	# Store y[i] = accumulator (lower double)
	vmovsd %xmm0, 8(%r11, %rbx, 8)

	# Increment i
	addq $1, %rbx
	cmpq %rdi, %rbx
	jl .Louter_loop

.Lfunc_end:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
