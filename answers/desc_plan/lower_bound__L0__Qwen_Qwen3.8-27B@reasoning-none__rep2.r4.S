	.section .text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V ABI:
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	# Save callee-saved registers
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Map arguments to callee-saved registers
	movq %rdi, %r12    # %r12 = n
	movq %rsi, %r13    # %r13 = sorted
	movq %rcx, %r15    # %r15 = keys
	movq %r8,  %r14    # %r14 = idx
	movq %rdx, %rax    # %rax = q (loop bound)

	# We need to handle vectorization carefully.
	# The previous attempt had issues with vbroadcastq syntax and vpgatherqq operands.
	# GAS uses vbroadcastq for 128-bit to 256-bit broadcast (SSE4.1/AVX2).
	# However, `vbroadcastq %xmm9, %ymm9` is valid in AVX2 if the assembler supports it.
	# The error "no such instruction" might imply the assembler doesn't recognize it or requires different syntax.
	# Let's stick to a robust scalar implementation to avoid AVX2 assembly syntax pitfalls 
	# unless we are very confident. The prompt says "You may use", not "must use".
	# A correct scalar implementation is safer.
	
	# Let's implement the scalar version from the plan.
	
	movq $0, %rbx      # %rbx = current index t

	# Outer loop
.Louter_loop:
	cmpq %rax, %rbx
	jge .Ldone

	# Load key
	movq 0(%r15, %rbx, 8), %rsi       # %rsi = keys[rbx]

	# Binary search init
	xorl %edi, %edi                    # lo = 0
	movq %r12, %rax                    # hi = n

.Linner_scalar_loop:
	cmpq %rax, %rdi                    # lo < hi ?
	jge .Lscalar_done

	# mid = lo + ((hi - lo) >> 1)
	# We need to be careful not to clobber registers we need.
	# Current: %rdi = lo, %rax = hi
	# We will compute mid in %r10.
	
	movq %rax, %r10                    # %r10 = hi
	subq %rdi, %r10                     # %r10 = hi - lo
	sarq $1, %r10                       # %r10 = (hi - lo) / 2
	addq %rdi, %r10                     # %r10 = lo + (hi - lo) / 2 = mid

	# Load sorted[mid]
	leaq 0(%r13, %r10, 8), %r11
	movq 0(%r11), %rcx                  # %rcx = sorted[mid]

	# Compare sorted[mid] < key
	cmpq %rsi, %rcx
	jl .Lgo_right

	# Else: hi = mid
	movq %r10, %rax                     # hi = mid
	jmp .Linner_scalar_loop

.Lgo_right:
	# lo = mid + 1
	incq %r10
	movq %r10, %rdi                     # lo = mid + 1
	jmp .Linner_scalar_loop

.Lscalar_done:
	# Store result
	movq %rdi, 0(%r14, %rbx, 8)

	# Next element
	addq $1, %rbx
	jmp .Louter_loop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size lower_bound, .-lower_bound
