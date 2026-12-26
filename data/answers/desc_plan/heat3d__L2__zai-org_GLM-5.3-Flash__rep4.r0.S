# heat3d(long tsteps, long n, double *A, double *B)
# GNU as, AT&T syntax, x86-64 System V, AVX (256-bit) only.
#
# Explicit 3-D heat stencil: per time step
#   B = A + 0.125*(D_i A + D_j A + D_k A)   on interior points (1..n-2)^3
#   A = B + 0.125*(...)                     likewise,
# boundaries of both arrays are never written.
#
# Register map (callee-saved):
#   r15 = tsteps countdown, r13 = src base, r14 = dst base
#   rbx = Q = 8n^2 (plane stride, bytes), r12 = P = 8n (row stride, bytes)
#   rbp = r = (n-2) & 3 (tail lanes)
# Volatile (no calls, so they survive):
#   rdi = m = n-2, rdx = -P, rsi = -Q (negative-stride neighbor addressing)
#   rcx = walking source pointer, r11 = walking destination pointer
#   r8/r9/r10 = i/j/vector counters, rax = scratch
# ymm0..3 scratch, ymm15 = 0.125 broadcast, ymm14 = tail store mask.

	.text
	.globl heat3d
	.type heat3d, @function
	.align 16
heat3d:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Save arguments: r15 = tsteps, r13 = A, r14 = B
	mov %rdi, %r15
	mov %rdx, %r13
	mov %rcx, %r14

	# m = n - 2 (interior points per axis); guard against n <= 2
	lea -2(%rsi), %rdi
	test %rdi, %rdi
	jle .Ldone

	# Strides in bytes
	mov %rsi, %r12
	shl $3, %r12                # r12 = P = 8n
	mov %r12, %rbx
	imul %rsi, %rbx             # rbx = Q = 8*n*n
	mov %r12, %rdx
	neg %rdx                    # rdx = -P  (j-1 neighbor)
	mov %rbx, %rsi
	neg %rsi                    # rsi = -Q  (i-1 neighbor)

	# r = m & 3 (leftover interior columns after full 4-lane vectors)
	mov %rdi, %rbp
	and $3, %rbp

	# ymm15 = 0.125 broadcast
	vbroadcastsd .Lo125(%rip), %ymm15
	# ymm14 = lane mask for the masked tail store (entry r of 4-entry table)
	lea .Lmasktab(%rip), %rax
	mov %rbp, %r10
	shl $5, %r10
	vmovdqa (%rax,%r10), %ymm14

	# ------------------------------------------------------------------
	# One half-step: src = r13, dst = r14.
	# Walking pointers start at element (1,1,1) = base + Q + P + 8.
	# Row advance per (i,j): 32q + 8r + 16 = 8n = P  (tail skipped: 32q+16).
	# Plane advance per i:   m*P + 2P = n*P = Q.
	# ------------------------------------------------------------------
	.macro HALF
	mov %rdi, %r8               # i counter
	lea (%r13,%r12), %rcx
	add %rbx, %rcx
	add $8, %rcx                # rcx = src + Q + P + 8  -> (1,1,1)
	lea (%r14,%r12), %r11
	add %rbx, %r11
	add $8, %r11                # r11 = dst + Q + P + 8
1:	mov %rdi, %r9               # j counter
2:	mov %rdi, %r10
	shr $2, %r10                # q = m >> 2 vector iterations
	je 4f
3:	# --- vector kernel: 4 doubles starting at interior column k ---
	vmovupd (%rcx), %ymm0       # center
	vmovupd (%rcx,%r12), %ymm2  # j+1
	vmovupd (%rcx,%rdx), %ymm3  # j-1
	vaddpd %ymm3, %ymm2, %ymm1  # Dj pair
	vmovupd (%rcx,%rbx), %ymm2  # i+1
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd (%rcx,%rsi), %ymm2  # i-1
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd 8(%rcx), %ymm2      # k+1
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd -8(%rcx), %ymm2     # k-1
	vaddpd %ymm2, %ymm1, %ymm1  # ymm1 = sum of 6 neighbors
	vaddpd %ymm0, %ymm0, %ymm0  # 2c
	vaddpd %ymm0, %ymm1, %ymm1  # sum6 + 2c
	vmulpd %ymm15, %ymm1, %ymm1 # 0.125*(sum6+2c) = c + 0.125*(Di+Dj+Dk)
	vmovupd %ymm1, (%r11)
	add $32, %rcx
	add $32, %r11
	dec %r10
	jnz 3b
4:	# --- masked tail: r leftover interior columns (skip if r == 0) ---
	test %rbp, %rbp
	jz 6f
	lea (,%rbp,8), %rax         # rax = 8*r bytes to advance
	vmovupd (%rcx), %ymm0
	vmovupd (%rcx,%r12), %ymm2
	vmovupd (%rcx,%rdx), %ymm3
	vaddpd %ymm3, %ymm2, %ymm1
	vmovupd (%rcx,%rbx), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd (%rcx,%rsi), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd 8(%rcx), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd -8(%rcx), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm0, %ymm0, %ymm0
	vaddpd %ymm0, %ymm1, %ymm1
	vmulpd %ymm15, %ymm1, %ymm1
	vmaskmovpd %ymm1, %ymm14, (%r11)   # store exactly r lanes
	add %rax, %rcx
	add %rax, %r11
6:	add $16, %rcx               # finish row: total advance 8n = P
	add $16, %r11
	dec %r9
	jnz 2b
	lea (%rcx,%r12,2), %rcx     # finish plane: total advance 8n^2 = Q
	lea (%r11,%r12,2), %r11
	dec %r8
	jnz 1b
	.endm

.Ltsteps:
	HALF                        # A -> B
	xchg %r13, %r14
	HALF                        # B -> A
	xchg %r13, %r14
	dec %r15
	jnz .Ltsteps

.Ldone:
	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	.size heat3d, .-heat3d

	.section .rodata
	.align 32
.Lo125:
	.quad 0x3fc0000000000000        # 0.125
	.align 32
.Lmasktab:                          # vmaskmovpd store masks (65-bit MSB per lane)
	.quad -1, -1, -1, -1            # r = 0 (unused; all lanes)
	.quad -1,  0,  0,  0            # r = 1
	.quad -1, -1,  0,  0            # r = 2
	.quad -1, -1, -1,  0            # r = 3
