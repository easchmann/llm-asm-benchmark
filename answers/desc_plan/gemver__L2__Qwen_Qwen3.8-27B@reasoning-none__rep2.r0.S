	.section .text
	.globl gemver
	.type gemver, @function
gemver:
	# Save callee-saved registers and set up stack frame
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	# Align stack to 32 bytes for AVX
	movq %rsp, %rsp
	andq $-32, %rsp
	subq $16, %rsp  # Extra space just in case, but we aligned already

	# Arguments:
	# %rdi: n
	# %rsi: alpha (in xmm0 for System V? No, floating point args are in xmm0-7)
	# Actually, System V AMD64 ABI:
	# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
	# Float args: xmm0, xmm1, xmm2, ...
	# Let's re-read the function signature and ABI mapping.
	# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
	# 
	# Int/Ptr:
	# 1. n       -> rdi
	# 2. alpha   -> xmm0
	# 3. beta    -> xmm1
	# 4. A       -> rdx
	# 5. u1      -> rcx
	# 6. v1      -> r8
	# 7. u2      -> r9
	# 8. v2      -> [rsp+8] (stack)
	# 9. w       -> [rsp+16]
	# 10. x      -> [rsp+24]
	# 11. y      -> [rsp+32]
	# 12. z      -> [rsp+40]
	
	# Wait, the order is: n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z
	# Let's verify the stack offsets.
	# After push rbp (8), push rbx (8), push r12 (8), push r13 (8), push r14 (8), push r15 (8), and then align.
	# The original RSP at function entry is %rsp.
	# The arguments are at %rsp+0, %rsp+8, etc. relative to the *original* RSP before the first push?
	# No, the first integer/pointer arg is rdi. The float args are in xmm.
	# The 7th integer/pointer arg would be on the stack.
	# Let's map again carefully:
	# 1. n (long) -> %rdi
	# 2. alpha (double) -> %xmm0
	# 3. beta (double) -> %xmm1
	# 4. A (double*) -> %rdx
	# 5. u1 (const double*) -> %rcx
	# 6. v1 (const double*) -> %r8
	# 7. u2 (const double*) -> %r9
	# 8. v2 (const double*) -> Stack offset 0 (from original rsp)
	# 9. w (double*) -> Stack offset 8
	# 10. x (double*) -> Stack offset 16
	# 11. y (const double*) -> Stack offset 24
	# 12. z (const double*) -> Stack offset 32

	# We need to access the stack arguments.
	# Current RSP has been modified. Let's use RBP to reference the original stack frame?
	# RBP = original RSP + 8 (after push rbp).
	# So original RSP = RBP - 8.
	# Stack args are at (RBP - 8) + offset.
	# v2 at (RBP - 8) + 0 = RBP - 8
	# w at RBP - 8 + 8 = RBP
	# x at RBP + 8
	# y at RBP + 16
	# z at RBP + 24

	movq %rdi, %r12      # r12 = n
	vmovsd %xmm0, %ymm0  # alpha to ymm0 (broadcast)
	vbroadcastsd %xmm0, %ymm0
	vmovsd %xmm1, %ymm1  # beta to ymm1 (broadcast)
	vbroadcastsd %xmm1, %ymm1
	movq %rdx, %r13      # r13 = A
	movq %rcx, %r14      # r14 = u1
	movq %r8, %r15       # r15 = v1
	movq %r9, %rbx       # rbx = u2
	# Load stack args
	movq -8(%rbp), %r11  # r11 = v2
	movq (%rbp), %r10    # r10 = w
	movq 8(%rbp), %r9     # r9 = x (reusing r9)
	movq 16(%rbp), %r8    # r8 = y
	movq 24(%rbp), %rcx   # rcx = z

	# Now we have:
	# r12 = n
	# r13 = A
	# r14 = u1
	# r15 = v1
	# rbx = u2
	# r11 = v2
	# r10 = w
	# r9 = x
	# r8 = y
	# rcx = z
	# ymm0 = alpha
	# ymm1 = beta

	# Step 1: A = A + u1 v1^T + u2 v2^T
	# i from 0 to n-1
	movq $0, %r14        # i counter? No, r14 is u1. Let's use %rax for i.
	movq $0, %rax        # i = 0
	movq %r12, %r15      # r15 = n for loop? No, r15 is v1. Let's use %rdi for n again? No, r12 is n.
	# Let's use %rax as i, %rdi as n limit.
	movq %r12, %rdi      # rdi = n
.Lstep1_outer:
	cmpq %rdi, %rax
	je .Lstep1_done
	# i is in %rax
	# Load u1[i] and u2[i]
	movq %r14, %rsi
	movq %rax, %rdx
	shlq $3, %rdx
	addq %rsi, %rdx
	vbroadcastsd (%rdx), %ymm2  # ymm2 = u1[i]
	
	movq %rbx, %rsi
	movq %rax, %rdx
	shlq $3, %rdx
	addq %rsi, %rdx
	vbroadcastsd (%rdx), %ymm3  # ymm3 = u2[i]

	# Inner loop j: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
	# j from 0 to n-1
	movq $0, %rax        # j counter
	movq %r12, %rdi      # n
.Lstep1_inner:
	cmpq %rdi, %rax
	je .Lstep1_inner_done
	# Process 4 elements
	movq %rax, %rsi
	shlq $3, %rsi        # rsis = j * 8
	# Load v1[j..j+3]
	movq %r15, %rdx
	addq %rsi, %rdx
	vmovupd 28(%rdx), %ymm4  # ymm4 = v1[j+3..j] ? No, vmovupd loads 32 bytes.
	vmovupd (%rdx), %ymm4    # ymm4 = v1[j..j+3]
	# Load v2[j..j+3]
	movq %r11, %rdx
	addq %rsi, %rdx
	vmovupd (%rdx), %ymm5    # ymm5 = v2[j..j+3]
	
	# Load A[i*n + j .. j+3]
	movq %r12, %rdx
	imulq %rax, %rdx       # i * n
	addq %rax, %rdx        # i*n + i? No.
	# A[i*n + j]
	movq %r12, %rdx
	imulq %rax, %rdx       # i * n
	addq %rsi, %rdx        # i*n + j*8
	# Wait, %rsi is j*8. So addq %rsi, %rdx is i*n + j*8? No, rdx is i*n (in elements? No, imulq %rax, %rdx multiplies n by i. That's element index.
	# We need byte offset.
	movq %r12, %rdx
	imulq %rax, %rdx
	shlq $3, %rdx          # i * n * 8
	addq %rsi, %rdx        # (i*n + j) * 8
	movq %r13, %rsi
	addq %rdx, %rsi
	vmovupd (%rsi), %ymm6  # ymm6 = A[i*n+j .. j+3]
	
	# ymm6 = ymm6 + ymm2 * ymm4 + ymm3 * ymm5
	# vfmadd132pd ymm6, ymm4, ymm2 -> ymm6 = ymm4*ymm2 + ymm6
	vfmadd132pd %ymm4, %ymm2, %ymm6
	vfmadd132pd %ymm5, %ymm3, %ymm6
	vmovupd %ymm6, (%rsi)
	
	addq $4, %rax
	jmp .Lstep1_inner
.Lstep1_inner_done:
	addq $1, %rax
	jmp .Lstep1_outer
.Lstep1_done:

	# Step 2: x = x + beta A^T y + z
	# We will process 4 columns of A at a time (i, i+1, i+2, i+3).
	# Outer loop i from 0 to n-1 step 4
	movq $0, %rax        # i
	movq %r12, %rdi      # n
.Lstep2_outer:
	cmpq %rdi, %rax
	je .Lstep2_done
	# Check if we can do a full vector of 4
	cmpq $4, %rdi
	jle .Lstep2_tail
	cmpq %rdi, %rax
	jae .Lstep2_done
	subq %rax, %rdi
	cmpq $4, %rdi
	jb .Lstep2_tail
	# Full vector
	vxorpd %ymm2, %ymm2  # acc = 0
	movq $0, %rbx        # j
	movq %r12, %rcx      # n
.Lstep2_inner:
	cmpq %rcx, %rbx
	je .Lstep2_inner_done
	# j is in rbx
	# Load y[j]
	movq %r8, %r11
	movq %rbx, %r10
	shlq $3, %r10
	addq %r11, %r10
	vbroadcastsd (%r10), %ymm3  # y[j]
	
	# Load A[j*n + i .. i+3]
	movq %r12, %r11
	imulq %rbx, %r11     # j * n
	addq %rax, %r11      # j*n + i
	shlq $3, %r11        # * 8
	movq %r13, %r10
	addq %r11, %r10
	vmovupd (%r10), %ymm4  # A segment
	
	vfmadd231pd %ymm4, %ymm3, %ymm2  # acc += A_seg * y[j]
	
	addq $1, %rbx
	jmp .Lstep2_inner
.Lstep2_inner_done:
	# Update x[i..i+3]
	movq %rax, %rbx
	shlq $3, %rbx
	movq %r9, %rcx
	addq %rbx, %rcx
	vmovupd (%rcx), %ymm5  # x[i..i+3]
	
	movq %rax, %rbx
	shlq $3, %rbx
	movq %rcx, %r11  # rcx is still z? No, rcx was used for n in inner loop.
	# We lost z pointer in rcx. We saved z in rcx earlier, but overwrote it.
	# Let's reload z or save it in a callee saved reg.
	# We didn't save z in a callee saved reg. Let's reload from stack.
	movq 24(%rbp), %rcx  # z
	movq %rax, %rbx
	shlq $3, %rbx
	addq %rcx, %rbx
	vmovupd (%rbx), %ymm6  # z[i..i+3]
	
	# x = x + beta * acc + z
	vfmadd132pd %ymm2, %ymm1, %ymm5  # x = x + acc * beta
	vaddpd %ymm6, %ymm5
	vmovupd %ymm5, (%rcx)  # Store to x
	
	addq $4, %rax
	jmp .Lstep2_outer
.Lstep2_tail:
	# Handle remaining columns one by one
.Lstep2_tail_loop:
	cmpq %r12, %rax
	je .Lstep2_done
	vxorpd %xmm2, %xmm2  # acc scalar
	movq $0, %rbx        # j
	movq %r12, %rcx      # n
.Lstep2_tail_inner:
	cmpq %rcx, %rbx
	je .Lstep2_tail_inner_done
	movq %r8, %r11
	movq %rbx, %r10
	shlq $3, %r10
	addq %r11, %r10
	movsd (%r10), %xmm3  # y[j]
	
	movq %r12, %r11
	imulq %rbx, %r11
	addq %rax, %r11
	shlq $3, %r11
	movq %r13, %r10
	addq %r11, %r10
	movsd (%r10), %xmm4  # A[j*n + i]
	
	vfmaddsd %xmm4, %xmm3, %xmm2  # acc += A * y
	
	addq $1, %rbx
	jmp .Lstep2_tail_inner
.Lstep2_tail_inner_done:
	# x[i] = x[i] + beta * acc + z[i]
	movq %rax, %rbx
	shlq $3, %rbx
	movq %r9, %rcx
	addq %rbx, %rcx
	movsd (%rcx), %xmm5  # x[i]
	
	movq 24(%rbp), %r11  # z
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r11, %rbx
	movsd (%rbx), %xmm6  # z[i]
	
	vfmaddsd %xmm2, %ymm1, %xmm5  # x = x + acc * beta
	vaddsd %xmm6, %xmm5
	movsd %xmm5, (%rcx)
	
	addq $1, %rax
	jmp .Lstep2_tail_loop
.Lstep2_done:

	# Step 3: w = w + alpha A x
	# i from 0 to n-1
	movq $0, %rax        # i
	movq %r12, %rdi      # n
.Lstep3_outer:
	cmpq %rdi, %rax
	je .Lstep3_done
	vxorpd %ymm2, %ymm2  # acc
	movq $0, %rbx        # j
	movq %r12, %rcx      # n
.Lstep3_inner:
	cmpq $4, %rcx
	jb .Lstep3_inner_tail
	cmpq %rbx, %rcx
	jae .Lstep3_inner_done
	# Process 4
	movq %rax, %r11
	imulq %r12, %r11
	shlq $3, %r11
	addq %rbx, %r11
	shlq $3, %r11       # (i*n + j) * 8
	movq %r13, %r10
	addq %r11, %r10
	vmovupd (%r10), %ymm3  # A row segment
	
	movq %rbx, %r10
	shlq $3, %r10
	movq %r9, %r11
	addq %r10, %r11
	vmovupd (%r11), %ymm4  # x segment
	
	vfmadd231pd %ymm3, %ymm4, %ymm2  # acc += A * x
	addq $4, %rbx
	jmp .Lstep3_inner
.Lstep3_inner_tail:
	cmpq %rbx, %rcx
	je .Lstep3_inner_done
	movq %rax, %r11
	imulq %r12, %r11
	addq %rbx, %r11
	shlq $3, %r11
	movq %r13, %r10
	addq %r11, %r10
	movsd (%r10), %xmm3
	
	movq %rbx, %r10
	shlq $3, %r10
	movq %r9, %r11
	addq %r10, %r11
	movsd (%r11), %xmm4
	
	vfmaddsd %xmm3, %xmm4, %xmm2
	addq $1, %rbx
	jmp .Lstep3_inner
.Lstep3_inner_done:
	# Reduce ymm2 to scalar
	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm4
	vaddpd %xmm3, %xmm4
	vshufpd $1, %xmm4, %xmm4
	vaddpd %xmm4, %xmm4
	# xmm4 = dot product
	movq %rax, %rbx
	shlq $3, %rbx
	movq %r10, %r11     # w
	addq %rbx, %r11
	movsd (%r11), %xmm5  # w[i]
	vmulsd %ymm0, %xmm4  # dot * alpha
	vaddsd %xmm4, %xmm5
	movsd %xmm5, (%r11)
	
	addq $1, %rax
	jmp .Lstep3_outer
.Lstep3_done:

	# Epilogue
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gemver, .-gemver
