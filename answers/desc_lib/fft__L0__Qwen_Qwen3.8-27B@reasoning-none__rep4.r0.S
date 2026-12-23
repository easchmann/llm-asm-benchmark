	.text
	.globl fft
	.type fft, @function

fft:
	# %rdi = n, %rsi = tw, %rdx = x, %rcx = y
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbx

	mov %rdi, %r12   # r12 = n
	mov %rsi, %r13   # r13 = tw
	mov %rdx, %r14   # r14 = x
	mov %rcx, %r15   # r15 = y

	# Handle n = 1
	cmp $1, %r12
	je .L_n1

	# Compute bits = log2(n)
	mov %r12, %rax
	dec %rax
	bsr %rax, %rax
	inc %rax
	mov %rax, %rbp   # rbp = bits

	# Bit-reversal permutation
	mov $0, %rax      # i = 0
.L_bitrev_loop:
	cmp %r12, %rax
	je .L_bitrev_done

	# Compute bit-reversed index r of i
	mov %rax, %rcx    # rcx = i
	mov $0, %rdx      # r = 0
	mov $0, %r8       # b = 0
.L_bitrev_inner:
	cmp %rbp, %r8
	je .L_bitrev_store
	mov %rcx, %rax
	shr %r8d, %eax
	and $1, %eax
	mov %rbp, %r9
	dec %r9
	sub %r8, %r9
	shl %r9d, %eax
	or %eax, %edx
	inc %r8
	jmp .L_bitrev_inner

.L_bitrev_store:
	# r = %edx, i = original rax (but we overwrote it)
	# Let me save i before the inner loop.
	# I need to restructure.

	# Actually, let me save i first.
	mov %rax, %rcx    # Save i
	mov $0, %rdx      # r = 0
	mov $0, %r8       # b = 0
.L_bitrev_inner2:
	cmp %rbp, %r8
	je .L_bitrev_store2
	mov %rcx, %rax
	shr %r8d, %eax
	and $1, %eax
	mov %rbp, %r9
	dec %r9
	sub %r8, %r9
	shl %r9d, %eax
	or %eax, %edx
	inc %r8
	jmp .L_bitrev_inner2

.L_bitrev_store2:
	# r = %edx, i = %rcx
	sal $1, %rdx      # rdx = 2*r
	sal $1, %rcx      # rcx = 2*i
	movsd (%r14,%rcx,8), %xmm0
	movsd 8(%r14,%rcx,8), %xmm1
	movsd %xmm0, (%r15,%rdx,8)
	movsd %xmm1, 8(%r15,%rdx,8)
	inc %rax          # i++
	jmp .L_bitrev_loop

.L_bitrev_done:
	# Butterfly stages
	mov $2, %rax      # len = 2
.L_len_loop:
	cmp %r12, %rax
	jg .L_done

	mov %rax, %rbx    # rbx = len
	sal $1, %rax      # rax = 2*len (for next)

	mov %rbx, %rcx
	shr $1, %rcx      # rcx = half = len/2
	mov %r12, %rdx
	div %rbx          # rdx = step = n/len
	mov %rdx, %r8     # r8 = step

	mov $0, %r9       # s = 0
.L_s_loop:
	cmp %r12, %r9
	jge .L_len_next

	mov $0, %r11      # j = 0
.L_j_loop:
	cmp %rcx, %r11
	jge .L_s_next

	# Compute tw index
	mov %r11, %rax
	imul %r8, %rax    # rax = j * step
	sal $1, %rax      # rax = 2 * j * step

	movsd (%r13,%rax,8), %xmm0   # wr
	movsd 8(%r13,%rax,8), %xmm1  # wi

	# a index = 2*(s + j)
	mov %r9, %rax
	add %r11, %rax
	sal $1, %rax      # rax = 2*(s+j)
	movsd (%r15,%rax,8), %xmm2   # a[0]
	movsd 8(%r15,%rax,8), %xmm3  # a[1]

	# b index = 2*(s + j + half)
	mov %r9, %rdx
	add %r11, %rdx
	add %rcx, %rdx
	sal $1, %rdx      # rdx = 2*(s+j+half)
	movsd (%r15,%rdx,8), %xmm4   # b[0]
	movsd 8(%r15,%rdx,8), %xmm5  # b[1]

	# tr = wr*b0 - wi*b1
	# ti = wr*b1 + wi*b0
	mulsd %xmm4, %xmm6   # wr * b[0]
	mulsd %xmm5, %xmm7   # wi * b[1]
	subsd %xmm7, %xmm6   # tr

	mulsd %xmm5, %xmm7   # wr * b[1]
	mulsd %xmm4, %xmm8   # wi * b[0]
	addsd %xmm8, %xmm7   # ti

	# new_a0 = a0 + tr
	# new_a1 = a1 + ti
	# new_b0 = a0 - tr
	# new_b1 = a1 - ti
	addsd %xmm6, %xmm2   # new_a[0]
	addsd %xmm7, %xmm3   # new_a[1]
	subsd %xmm6, %xmm4   # new_b[0]
	subsd %xmm7, %xmm5   # new_b[1]

	# Store a
	mov %r9, %rax
	add %r11, %rax
	sal $1, %rax
	movsd %xmm2, (%r15,%rax,8)
	movsd %xmm3, 8(%r15,%rax,8)

	# Store b
	mov %r9, %rdx
	add %r11, %rdx
	add %rcx, %rdx
	sal $1, %rdx
	movsd %xmm4, (%r15,%rdx,8)
	movsd %xmm5, 8(%r15,%rdx,8)

	inc %r11
	jmp .L_j_loop

.L_s_next:
	add %rbx, %r9
	jmp .L_s_loop

.L_len_next:
	mov %rax, %rbx    # Wait, I need len for next iteration. Let me use a different register.
	# Actually, rax already has 2*len from earlier. Let me move it to rbx.
	mov %rax, %rax    # No, rax is still 2*len. Let me just use it.
	# I need to loop back with rax = 2*len.
	jmp .L_len_loop

.L_done:
.L_n1:
	# For n=1, we need to copy x to y
	# But for n>1, we already did the work.
	# For n=1, we jumped here directly.
	cmp $1, %r12
	jne .L_return

	# n == 1: copy x[0], x[1] to y[0], y[1]
	movsd 0(%r14), %xmm0
	movsd 8(%r14), %xmm1
	movsd %xmm0, 0(%r15)
	movsd %xmm1, 8(%r15)

.L_return:
	mov $0, %rax
	pop %rbx
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	ret

	.size fft, .-fft
	.section .note.GNU-stack, "", @progbits
