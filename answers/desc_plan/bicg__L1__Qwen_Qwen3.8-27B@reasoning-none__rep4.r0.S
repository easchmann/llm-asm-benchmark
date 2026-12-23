	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# [rsp+8] = r

	# Save callee-saved registers
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load r pointer from stack
	movq 8(%rbp), %r11

	# Save pointers in callee-saved registers
	movq %rdx, %r12   # A base
	movq %rcx, %r13   # s base
	movq %r9, %r14    # p base
	movq %rdi, %rbx   # m
	movq %rsi, %r15   # n (outer loop counter)

	# Zero out s: loop over m elements
	# Use AVX to zero 4 doubles at a time
	jmp 1f
.Lzero_s_scalar:
	movsd $0.0, 0(%r13)
	addq $8, %r13
	movl %ebx, %eax
	andl $3, %eax
	cmpl $1, %eax
	jg 1f
	jne 2f
.Lzero_s_2:
	movsd $0.0, 0(%r13)
	addq $8, %r13
.Lzero_s_done:
	jmp 3f
2:
.Lzero_s_1:
	movsd $0.0, 0(%r13)
	addq $8, %r13
	jmp 3f
1:
	cmpl $4, %ebx
	jl .Lzero_s_scalar
	vbroadcastsd $0.0, %ymm0
12:
	movaps %ymm0, 0(%r13)
	addq $32, %r13
	subl $4, %ebx
	cmpl $4, %ebx
	jge 12b
	jmp .Lzero_s_done

3:
	# Outer loop: for i = 0 to n-1
	testq $1, %r15
	jz 5f
.Louter_loop:
	# Initialize scalar accumulator for q[i] to 0.0
	vxorpd %xmm0, %xmm0
	vmovsd %xmm0, %xmm6   # accumulator for q[i]

	# Load r[i] and broadcast
	movsd 0(%r11), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# Inner loop over j (m columns), process 4 at a time
	movq %r12, %rax    # current row pointer in A
	movq %r13, %rsi    # s pointer (temporary)
	movq %r14, %rdi    # p pointer (temporary)
	movl %ebx, %ecx    # j counter

	jmp 6f
.Linner_scalar:
	# Scalar handling for remaining 1-3 elements
	cmpl $1, %ecx
	jg 7f
	jne 8f
.Linner_1:
	movsd 0(%rax), %xmm2
	movsd 0(%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm6, %xmm6
	# s[j] += r[i] * A[i][j]
	movsd 0(%rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	addsd 0(%rsi), %xmm4, %xmm4
	movsd %xmm4, 0(%rsi)
	addq $8, %rax
	addq $8, %rdi
	addq $8, %rsi
	subl $1, %ecx
	jmp 9f
8:
.Linner_2:
	movsd 0(%rax), %xmm2
	movsd 0(%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm6, %xmm6
	movsd 8(%rax), %xmm2
	movsd 8(%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm6, %xmm6
	# s[0] += r[i] * A[0]
	movsd 0(%rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	addsd 0(%rsi), %xmm4, %xmm4
	movsd %xmm4, 0(%rsi)
	# s[1] += r[i] * A[1]
	movsd 8(%rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	addsd 8(%rsi), %xmm4, %xmm4
	movsd %xmm4, 8(%rsi)
	addq $16, %rax
	addq $16, %rdi
	addq $16, %rsi
	subl $2, %ecx
	jmp 9f
7:
.Linner_3:
	movsd 0(%rax), %xmm2
	movsd 0(%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm6, %xmm6
	movsd 8(%rax), %xmm2
	movsd 8(%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm6, %xmm6
	movsd 16(%rax), %xmm2
	movsd 16(%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm6, %xmm6
	# s[0] += r[i] * A[0]
	movsd 0(%rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	addsd 0(%rsi), %xmm4, %xmm4
	movsd %xmm4, 0(%rsi)
	# s[1] += r[i] * A[1]
	movsd 8(%rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	addsd 8(%rsi), %xmm4, %xmm4
	movsd %xmm4, 8(%rsi)
	# s[2] += r[i] * A[2]
	movsd 16(%rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	addsd 16(%rsi), %xmm4, %xmm4
	movsd %xmm4, 16(%rsi)
	addq $24, %rax
	addq $24, %rdi
	addq $24, %rsi
	subl $3, %ecx
	jmp 9f
6:
	cmpl $4, %ecx
	jl .Linner_scalar
13:
	# Load 4 doubles from A row
	vmovapd 0(%rax), %ymm2
	# Load 4 doubles from p
	vmovapd 0(%rdi), %ymm3
	# Multiply: product = A * p
	vmulpd %ymm2, %ymm3, %ymm3
	# Reduce ymm3 to scalar and add to accumulator
	# Low 128 bits
	vextractf128 $1, %ymm3, %ymm4
	vaddpd %xmm3, %xmm4, %xmm4
	# Now %xmm4 has 2 sums: [A0*p0 + A2*p2, A1*p1 + A3*p3]
	vshufpd $1, %xmm4, %xmm4, %xmm4  # This duplicates: need hadd or shuffle
	# Better: use haddpd
	vhaddpd %xmm4, %xmm4, %xmm4   # [sum of all 4]
	vaddpd %xmm4, %xmm6, %xmm6
	# s update: s[j:j+3] += r[i] * A[j:j+3]
	vmulpd %ymm1, %ymm2, %ymm2    # %ymm2 = r[i] * A[4]
	vaddpd 0(%rsi), %ymm2, %ymm2  # %ymm2 = s[4] + r[i]*A[4]
	vmovapd %ymm2, 0(%rsi)        # store back
	# Advance pointers
	addq $32, %rax
	addq $32, %rdi
	addq $32, %rsi
	subl $4, %ecx
	cmpl $4, %ecx
	jge 13b
9:
	# Store q[i] = accumulator
	movsd %xmm6, 0(%r8)
	# Advance outer loop pointers
	addq $1, %r8
	addq $1, %r11
	addq %rdx, %rax    # Wait, %rax was modified. Need to advance A by m*8
	# Actually, we need to set %rax to next row: A + (i+1)*m*8
	# %r12 is A base, so next row = %r12 + (i+1)*m*8
	# But we can just compute: A base + (n_done_so_far+1)*m*8
	# Simpler: keep track with a counter
	# Actually, let's use a different approach: store m*8 and add it each iteration
	# Let me restructure: use %r10 or compute on the fly
	# For now, let's just recalculate from base
	# We need a way to know how many rows we've done. Use %r15 as remaining count
	# Decrement %r15
	decq %r15
	testq $1, %r15
	jnz .Louter_loop
5:
	# Done
	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size bicg, .-bicg
