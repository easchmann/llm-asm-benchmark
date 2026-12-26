	.section .text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq %rdi, %r11        # save tsteps in r11
	cmpq $3, %rsi
	jl  .Ldone            # n < 3: nothing to do
	cmpq $0, %r11
	jle .Ldone            # tsteps <= 0: nothing to do

	# row_stride_bytes = n * 8
	movq %rsi, %rbx
	shlq $3, %rbx          # rbx = n*8

	# interior width in elements: n-2
	movq %rsi, %r12
	subq $2, %r12          # r12 = n-2

	# number of full 4-wide vectors per row
	movq %r12, %r13
	shrq $2, %r13          # r13 = (n-2)/4  -> vec_count

	# remainder elements
	movq %r12, %r14
	andq $3, %r14          # r14 = (n-2)%4  -> rem

	# Load constant 0.2 into xmm0, broadcast to ymm0
	movsd .Lhalf, %xmm0    # actually 0.2, see label
	vbroadcastsd %xmm0, %ymm0   # ymm0 = 0.2 broadcast

	# time loop
.Ltime_loop:
	cmpq $0, %r11
	jle .Ldone

	# ---- Pass 1: A -> B ----
	# i from 1 to n-2
	movq $1, %r12          # i
	# ptr_A_row = A + i*stride
	leaq (%rdx,%rbx), %r14   # A + 1*stride  (i=1)
	leaq (%rcx,%rbx), %r15   # B + 1*stride

.Lp1_row:
	cmpq %r13, %r12        # compare i with n-2? Actually i <= n-2. Wait: r12 was reused.
	# Oops: r12 was set to n-2 earlier, but now we use r12 as i. We need a different register for n_minus_2.
	# Let's fix: use r10 for n_minus_2? But we only pushed rbx,r12-r15,r11.
	# Better: restructure. Let's save n_minus_2 in a local variable or recompute.
	# Since we only have limited callee-saved, let's use a different approach:
	# We'll use the fact that n is in rsi (not clobbered until we use it).
	# Actually rsi is still n. We can recompute n-2 when needed, or save it.
	# Let's save n_minus_2 in a local stack slot? No, let's just use rsi - 2 each time, or save in a register we haven't used.
	# We have r12-r15 and rbx, r11. Let's use r12 for i, and recompute n_minus_2 from rsi when needed.

	# Redo:
	# i loop: i from 1 to n-2
	# We'll use r12 as i.
	# Condition: i < n-1  (since i <= n-2)
	# Let's use a counter approach: i from 1 to n-2, so total n-2 iterations.

	# Actually let's restart the row loop properly.

	# For pass 1:
	movq $1, %r12          # i = 1
.Lp1_row_start:
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %r12        # i < n-1 ?
	jge .Lp1_row_done      # i >= n-1, done with rows

	# j vector loop
	movq %r13, %rax        # vec_count
	movq $1, %rcx          # j = 1
	jmp .Lp1_vec_check

.Lp1_vec_body:
	# Load from A: center at A + i*stride + j*8
	# ptr_A_row = rdx + i*stride, we have r14 = A + i*stride
	# center: r14 + j*8
	# left:   r14 + (j-1)*8
	# right:  r14 + (j+1)*8
	# up:     r14 - stride + j*8
	# down:   r14 + stride + j*8

	# Compute addresses
	movq %r14, %rdx        # temp
	leaq (%rdx,%rcx,8), %rdx    # rdx = A + i*stride + j*8 (center)

	# center
	vmovupd (%rdx), %ymm1
	# left: center - 8
	vmovupd -8(%rdx), %ymm2
	# right: center + 8
	vmovupd 8(%rdx), %ymm3
	# up: center - stride
	vmovupd -%rbx(%rdx), %ymm4
	# down: center + stride
	vmovupd %rbx(%rdx), %ymm5

	# sum
	vaddpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm4, %ymm1, %ymm1
	vaddpd %ymm5, %ymm1, %ymm1

	# multiply by 0.2
	vmulpd %ymm0, %ymm1, %ymm1

	# store to B: B + i*stride + j*8
	# r15 = B + i*stride
	leaq (%r15,%rcx,8), %rdx
	vmovupd %ymm1, (%rdx)

	# j += 4
	addq $4, %rcx
	movq %r13, %rax
.Lp1_vec_check:
	cmpq %rax, %rcx        # j <= 1 + 4*(vec_count-1) + 4? Actually j < 1 + 4*vec_count
	jl  .Lp1_vec_body

	# Scalar tail
	movq $1, %rax
	addq %r13, %rax
	leaq (%rax,1), %rax    # rax = 1 + vec_count
	# j starts at 1 + 4*vec_count
	movq %r13, %rax
	leaq (%rax,4), %rax    # rax = 4*vec_count
	incl %rax              # rax = 4*vec_count + 1
	movq %rax, %rcx        # j = 4*vec_count + 1

.Lp1_scalar_check:
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %rcx        # j < n-1 ?
	jge .Lp1_row_next

	# Load scalar from A
	movq %r14, %rdx
	leaq (%rdx,%rcx,8), %rdx    # rdx = A + i*stride + j*8
	movsd (%rdx), %xmm1
	movsd -8(%rdx), %xmm2
	movsd 8(%rdx), %xmm3
	movsd -%rbx(%rdx), %xmm4
	movsd %rbx(%rdx), %xmm5

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1
	mulsd %xmm0, %xmm1

	# Store to B
	movq %r15, %rdx
	leaq (%rdx,%rcx,8), %rdx
	movsd %xmm1, (%rdx)

	incl %rcx
	jmp .Lp1_scalar_check

.Lp1_row_next:
	incl %r12              # i++
	addq %rbx, %r14        # ptr_A_row += stride
	addq %rbx, %r15        # ptr_B_row += stride
	jmp .Lp1_row_start

.Lp1_row_done:
	# ---- Pass 2: B -> A ----
	movq $1, %r12          # i = 1
	leaq (%rcx,%rbx), %r14   # r14 = B + 1*stride (source)
	leaq (%rdx,%rbx), %r15   # r15 = A + 1*stride (dest)

.Lp2_row_start:
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %r12
	jge .Lp2_row_done

	# Vector loop
	movq %r13, %rax
	movq $1, %rcx
	jmp .Lp2_vec_check

.Lp2_vec_body:
	movq %r14, %rdx
	leaq (%rdx,%rcx,8), %rdx
	vmovupd (%rdx), %ymm1
	vmovupd -8(%rdx), %ymm2
	vmovupd 8(%rdx), %ymm3
	vmovupd -%rbx(%rdx), %ymm4
	vmovupd %rbx(%rdx), %ymm5

	vaddpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm4, %ymm1, %ymm1
	vaddpd %ymm5, %ymm1, %ymm1
	vmulpd %ymm0, %ymm1, %ymm1

	leaq (%r15,%rcx,8), %rdx
	vmovupd %ymm1, (%rdx)

	addq $4, %rcx
	movq %r13, %rax
.Lp2_vec_check:
	cmpq %rax, %rcx
	jl  .Lp2_vec_body

	# Scalar tail
	movq %r13, %rax
	leaq (%rax,4), %rax
	incl %rax
	movq %rax, %rcx

.Lp2_scalar_check:
	movq %rsi, %rax
	decq %rax
	cmpq %rax, %rcx
	jge .Lp2_row_next

	movq %r14, %rdx
	leaq (%rdx,%rcx,8), %rdx
	movsd (%rdx), %xmm1
	movsd -8(%rdx), %xmm2
	movsd 8(%rdx), %xmm3
	movsd -%rbx(%rdx), %xmm4
	movsd %rbx(%rdx), %xmm5

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1
	mulsd %xmm0, %xmm1

	movq %r15, %rdx
	leaq (%rdx,%rcx,8), %rdx
	movsd %xmm1, (%rdx)

	incl %rcx
	jmp .Lp2_scalar_check

.Lp2_row_next:
	incl %r12
	addq %rbx, %r14
	addq %rbx, %r15
	jmp .Lp2_row_start

.Lp2_row_done:
	decq %r11             # tsteps--
	jmp .Ltime_loop

.Ldone:
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.align 8
	.type .Lhalf, @object
	.size .Lhalf, 8
.Lhalf:
	.long 0x00000000, 0x3FBB3333   # 0.2 as double: 0x3FBB333333333333
	# Actually 0.2 in IEEE 754 double is 0x3FBB333333333333
	# low 32 bits: 0x33333333, high 32 bits: 0x3FBB3333
	# In little-endian, .long order is low, high
