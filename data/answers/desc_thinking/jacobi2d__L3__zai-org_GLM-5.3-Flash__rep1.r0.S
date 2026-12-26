# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# For each of tsteps iterations:
#   B[i][j] = 0.2*(A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])  for 1<=i,j<=n-2
#   A[i][j] = 0.2*(B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])  for 1<=i,j<=n-2
# Borders are untouched. Uses AVX (4 doubles per vector) with a scalar tail;
# no AVX-512, no external calls.

	.text
	.globl jacobi2d
	.type  jacobi2d, @function
	.align 16
jacobi2d:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	vbroadcastsd .LC020(%rip), %ymm5     # ymm5 = 0.2 broadcast

	mov %rdx, %r8                        # r8 = src base (A)
	mov %rcx, %r9                        # r9 = dst base (B)
	mov $2, %r15d                        # sweeps per timestep

# ---- one sweep: dst <- stencil(src) for all interior elements ----
.Lsweep:
	mov %r8, %r10                        # r10 = src row i-1 (starts at row 0)
	lea (%r8,%rsi,8), %r11               # r11 = src row i   (starts at row 1)
	lea (%r8,%rsi,16), %r12              # r12 = src row i+1 (starts at row 2)
	lea (%r9,%rsi,8), %r13               # r13 = dst row i   (starts at row 1)
	mov %rsi, %r14
	sub $2, %r14                         # r14 = number of interior rows (n-2)
	mov %rsi, %rcx
	sub $2, %rcx                         # rcx = last interior column index (n-2)
	mov %rsi, %rax
	sub $5, %rax
	sal $3, %rax                         # rax = max byte offset for a full-vector start (n-5)*8

.Li_loop:
	mov $8, %ebx                         # rbx = byte offset of column j=1 within the row
	cmp %rax, %rbx
	jg .Ltail                            # skip vector loop if no full vector fits
.Ljv:
	vmovupd (%r11,%rbx), %ymm0           # cur  = src[i][j..j+3]
	vaddpd (%r10,%rbx), %ymm0, %ymm0     # + up   = src[i-1][j..j+3]
	vaddpd (%r12,%rbx), %ymm0, %ymm0     # + down = src[i+1][j..j+3]
	vaddpd -8(%r11,%rbx), %ymm0, %ymm0   # + left = src[i][j-1..j+2]
	vaddpd 8(%r11,%rbx), %ymm0, %ymm0    # + right= src[i][j+1..j+4]
	vmulpd %ymm5, %ymm0, %ymm0           # * 0.2
	vmovupd %ymm0, (%r13,%rbx)           # dst[i][j..j+3] = result
	add $32, %rbx
	cmp %rax, %rbx
	jle .Ljv
.Ltail:
	mov %rbx, %rdx                       # rdX = first column not covered by vectors
	shr $3, %rdx                         # (byte offset -> column index)
.Lsc:
	vmovsd (%r11,%rdx,8), %xmm0
	vaddsd (%r10,%rdx,8), %xmm0, %xmm0
	vaddsd (%r12,%rdx,8), %xmm0, %xmm0
	vaddsd -8(%r11,%rdx,8), %xmm0, %xmm0
	vaddsd 8(%r11,%rdx,8), %xmm0, %xmm0
	vmulsd %xmm5, %xmm0, %xmm0
	vmovsd %xmm0, (%r13,%rdx,8)
	inc %rdx
	cmp %rcx, %rdx
	jle .Lsc

	lea (%r10,%rsi,8), %r10              # advance all row pointers by one row
	lea (%r11,%rsi,8), %r11
	lea (%r12,%rsi,8), %r12
	lea (%r13,%rsi,8), %r13
	dec %r14
	jne .Li_loop

# ---- sweep bookkeeping: two sweeps per timestep, alternating src/dst ----
	dec %r15
	jne .Lswap                           # first sweep of this timestep done -> swap
	xchg %r8, %r9                        # second sweep done: restore A/B roles
	dec %rdi
	jz .Ldone
	mov $2, %r15d
	jmp .Lsweep
.Lswap:
	xchg %r8, %r9
	jmp .Lsweep
.Ldone:
	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
	.size jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.LC020:
	.double 0.2
