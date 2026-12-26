	.text
	.globl heat3d
	.p2align 4

# void heat3d(long tsteps, long n, double *A, double *B)
# System V ABI:
#   rdi = tsteps
#   rsi = n
#   rdx = A (double*)
#   rcx = B (double*)

# We compute tsteps iterations of:
#   B[i,j,k] = A[i,j,k] + 0.125 * (D_i A + D_j A + D_k A)   for 1<=i,j,k<=n-2
#   A[i,j,k] = B[i,j,k] + 0.125 * (D_i B + D_j B + D_k B)   for 1<=i,j,k<=n-2
# where D_x is the second difference in direction x.

# Index: (i,j,k) -> linear index = (i*n + j)*n + k = i*n^2 + j*n + k

# We use a .rodata constant for 0.125 (1/8).

	.section .rodata
	.p2align 3
.LC0:
	.long 1063132355
	.long 1072693248
	# This is 0.125 in IEEE 754 double: 0x3F80000000000000
	# 0x3F800000 = 1063132352 ... let me compute properly
	# 0.125 = 2^-3. IEEE 754 double: sign=0, exp=1023-3=1020=0x3FC, mantissa=0
	# So bits: 0 01111111100 000...0
	# exp field: 1020 = 0x3FC
	# 0x3FC0000000000000
	# Let me recompute: 
	# sign=0, exponent=1020 (binary 1111111100), mantissa=0
	# Upper 32 bits: 0 11111111 00 0000 0000 0000 0000 0000 = 0x3F800000
	# Lower 32 bits: 0
	# So .long 1065353216, 0
	# 0x3F800000 = 3*16^7 + 15*16^6 + 8*16^5 = ...
	# Let me just use: 0x3F800000 = 1065353216 in decimal
	# 3*16^7 = 3*268435456 = 805306368
	# 15*16^6 = 15*16777216 = 251658240
	# 8*16^5 = 8*1048576 = 8388608
	# 805306368 + 251658240 = 1056964608 + 8388608 = 1065353216
	# Yes. So:
	# .long 1065353216, 0

# Actually let me redo: I'll just use the correct hex. In AT&T, I can write:
	# .quad 0x3F80000000000000

# Let me redo the .rodata properly:
	.section .rodata
	.p2align 3
.LC_half_eighth:
	.quad 0x3F80000000000000   # 0.125

	.text
	.p2align 4

heat3d:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# Save arguments to callee-saved registers
	movq %rdi, %r12   # r12 = tsteps
	movq %rsi, %r13   # r13 = n
	movq %rdx, %r14   # r14 = A
	movq %rcx, %r15   # r15 = B

	# Precompute n^2
	movq %r13, %rax
	imulq %r13, %rax  # rax = n*n
	movq %rax, %rbx   # rbx = n^2

	# Outer loop over tsteps
	movq $0, %r8       # step counter
.Louter_loop:
	cmpq %r12, %r8
	je .Ldone

	# === Step 1: Compute B = A + 0.125 * laplacian(A) for interior points ===
	# Loop i from 1 to n-2 (inclusive)
	movq $1, %r9       # i
.Li_loop_1:
	movq %r13, %r11    # r11 = n
	decq %r11          # r11 = n-1
	cmpq %r11, %r9
	jae .Li_loop_1_done

	# Loop j from 1 to n-2
	movq $1, %r10      # j
.Lj_loop_1:
	movq %r13, %r11
	decq %r11
	cmpq %r11, %r10
	jae .Lj_loop_1_done

	# Precompute i*n^2
	movq %r9, %rax
	imulq %rbx, %rax   # rax = i*n^2

	# Precompute (i+1)*n^2 and (i-1)*n^2
	movq %rbx, %rcx
	addq %rax, %rcx    # rcx = (i+1)*n^2
	subq %rbx, %rax    # rax = (i-1)*n^2 ... wait, we need i*n^2 still
	# Let me restructure. Let's keep:
	# rax = i*n^2
	# rdx = (i+1)*n^2
	# r8 = (i-1)*n^2
	movq %r9, %rax
	imulq %rbx, %rax   # rax = i*n^2
	movq %rax, %rdx
	addq %rbx, %rdx    # rdx = (i+1)*n^2
	movq %rax, %r8
	subq %rbx, %r8     # r8 = (i-1)*n^2

	# Loop k from 1 to n-2
	movq $1, %r11      # k
.Lk_loop_1:
	movq %r13, %rax
	decq %rax
	cmpq %rax, %r11
	jae .Lk_loop_1_done

	# Compute linear index: idx = i*n^2 + j*n + k
	movq %r10, %rax
	imulq %r13, %rax   # rax = j*n
	addq %r11, %rax    # rax = j*n + k
	addq %r14, %rax    # rax = A + (j*n+k)*... no wait, r14 is pointer
	# Actually, let's compute byte offset from base pointer r14 (A)
	# offset = (i*n^2 + j*n + k) * 8
	# Let me compute element index first
	movq %r9, %rax
	imulq %rbx, %rax   # rax = i*n^2
	movq %r10, %rcx
	imulq %r13, %rcx   # rcx = j*n
	addq %r11, %rcx    # rcx = j*n + k
	addq %rax, %rcx    # rcx = idx (element index)

	# Now load the 7 points from A (r14)
	# A[idx]
	movsd (%r14,%rcx,8), %xmm0    # center
	# A[idx + n^2] = A[(i+1,j,k)]
	leaq (%rcx,%rbx), %rax
	movsd (%r14,%rax,8), %xmm1    # i+1
	# A[idx - n^2] = A[(i-1,j,k)]
	leaq (%rcx,%rbx,1), %rax
	subq %rbx, %rax
	movsd (%r14,%rax,8), %xmm2    # i-1
	# A[idx + n] = A[(i,j+1,k)]
	leaq (%rcx,%r13), %rax
	movsd (%r14,%rax,8), %xmm3    # j+1
	# A[idx - n] = A[(i,j-1,k)]
	leaq (%rcx,%r13,1), %rax
	subq %r13, %rax
	movsd (%r14,%rax,8), %xmm4    # j-1
	# A[idx + 1] = A[(i,j,k+1)]
	leaq 1(%rcx), %rax
	movsd (%r14,%rax,8), %xmm5    # k+1
	# A[idx - 1] = A[(i,j,k-1)]
	leaq -1(%rcx), %rax
	movsd (%r14,%rax,8), %xmm6    # k-1

	# Compute D_i = (i+1) - 2*center + (i-1)
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7        # xmm7 = 2*center
	subsd %xmm7, %xmm1         # xmm1 = (i+1) - 2*center
	addsd %xmm2, %xmm1         # xmm1 = D_i

	# Compute D_j = (j+1) - 2*center + (j-1)
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7        # xmm7 = 2*center
	subsd %xmm7, %xmm3         # xmm3 = (j+1) - 2*center
	addsd %xmm4, %xmm3         # xmm3 = D_j

	# Compute D_k = (k+1) - 2*center + (k-1)
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7        # xmm7 = 2*center
	subsd %xmm7, %xmm5         # xmm5 = (k+1) - 2*center
	addsd %xmm6, %xmm5         # xmm5 = D_k

	# Sum = D_i + D_j + D_k
	addsd %xmm3, %xmm1
	addsd %xmm5, %xmm1

	# B[idx] = A[idx] + 0.125 * Sum
	movsd %.LC_half_eighth, %xmm7
	mulsd %xmm1, %xmm7         # xmm7 = 0.125 * Sum
	addsd %xmm7, %xmm0         # xmm0 = A[idx] + 0.125*Sum

	# Store to B (r15)
	movsd %xmm0, (%r15,%rcx,8)

	incl %r11
	jmp .Lk_loop_1
.Lk_loop_1_done:

	incl %r10
	jmp .Lj_loop_1
.Lj_loop_1_done:

	incl %r9
	jmp .Li_loop_1
.Li_loop_1_done:

	# === Step 2: Compute A = B + 0.125 * laplacian(B) for interior points ===
	# Loop i from 1 to n-2
	movq $1, %r9
.Li_loop_2:
	movq %r13, %r11
	decq %r11
	cmpq %r11, %r9
	jae .Li_loop_2_done

	# Loop j from 1 to n-2
	movq $1, %r10
.Lj_loop_2:
	movq %r13, %r11
	decq %r11
	cmpq %r11, %r10
	jae .Lj_loop_2_done

	# Loop k from 1 to n-2
	movq $1, %r11
.Lk_loop_2:
	movq %r13, %rax
	decq %rax
	cmpq %rax, %r11
	jae .Lk_loop_2_done

	# Compute linear index
	movq %r9, %rax
	imulq %rbx, %rax   # rax = i*n^2
	movq %r10, %rcx
	imulq %r13, %rcx   # rcx = j*n
	addq %r11, %rcx    # rcx = j*n + k
	addq %rax, %rcx    # rcx = idx

	# Load from B (r15)
	movsd (%r15,%rcx,8), %xmm0    # center
	leaq (%rcx,%rbx), %rax
	movsd (%r15,%rax,8), %xmm1    # i+1
	leaq (%rcx,%rbx,1), %rax
	subq %rbx, %rax
	movsd (%r15,%rax,8), %xmm2    # i-1
	leaq (%rcx,%r13), %rax
	movsd (%r15,%rax,8), %xmm3    # j+1
	leaq (%rcx,%r13,1), %rax
	subq %r13, %rax
	movsd (%r15,%rax,8), %xmm4    # j-1
	leaq 1(%rcx), %rax
	movsd (%r15,%rax,8), %xmm5    # k+1
	leaq -1(%rcx), %rax
	movsd (%r15,%rax,8), %xmm6    # k-1

	# D_i
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7
	subsd %xmm7, %xmm1
	addsd %xmm2, %xmm1

	# D_j
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7
	subsd %xmm7, %xmm3
	addsd %xmm4, %xmm3

	# D_k
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7
	subsd %xmm7, %xmm5
	addsd %xmm6, %xmm5

	# Sum
	addsd %xmm3, %xmm1
	addsd %xmm5, %xmm1

	# A[idx] = B[idx] + 0.125 * Sum
	movsd %.LC_half_eighth, %xmm7
	mulsd %xmm1, %xmm7
	addsd %xmm7, %xmm0

	# Store to A (r14)
	movsd %xmm0, (%r14,%rcx,8)

	incl %r11
	jmp .Lk_loop_2
.Lk_loop_2_done:

	incl %r10
	jmp .Lj_loop_2
.Lj_loop_2_done:

	incl %r9
	jmp .Li_loop_2
.Li_loop_2_done:

	incl %r8
	jmp .Louter_loop

.Ldone:
	# Restore registers
	movq %rbp, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
