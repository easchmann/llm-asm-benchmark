	.section .rodata
	.align 8
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each sweep is one "phase". Phase k reads src and writes dst, then the
# two pointers are swapped. Phase 0 computes B from A, phase 1 computes A
# from B, and so on for 2*tsteps phases. The sum is evaluated left to right
# and multiplied by 0.2, matching the reference expression order. The inner
# loop is vectorized 4 wide with AVX2, and a scalar loop handles the tail.

jacobi2d:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	lea  (%rdi,%rdi), %r8        # r8  = phase counter = 2*tsteps
	mov  %rdx, %r10              # r10 = src base (A)
	mov  %rcx, %r11              # r11 = dst base (B)
	mov  %rsi, %r9
	shl  $3, %r9                 # r9  = row stride in bytes = n*8
	mov  %rsi, %rdi
	dec  %rdi
	imul %r9, %rdi               # rdi = (n-1)*stride (offset of last row)
	lea  -8(%r9), %r14           # r14 = (n-1)*8, exclusive column limit (byte offset)
	vbroadcastsd .LC0(%rip), %ymm15

.Lphase:
	test %r8, %r8
	jz   .Ldone

	lea  (%r10,%r9), %rbx        # rbx = src row 1
	lea  (%r11,%r9), %r12        # r12 = dst row 1
	lea  (%r10,%rdi), %rbp       # rbp = src row n-1 (end sentinel)

.Lrow:
	cmp  %rbp, %rbx
	jae  .Lrowsdone
	lea  (%rbx,%r9), %rsi        # rsi = src row i+1
	mov  %rbx, %r15
	sub  %r9, %r15               # r15 = src row i-1
	mov  $8, %r13                # r13 = byte offset of j=1

.Lvec:
	lea  32(%r13), %rax
	cmp  %r14, %rax
	ja   .Lscalar                # fewer than 4 interior elements left
	vmovupd (%rbx,%r13), %ymm0                 # center
	vaddpd  -8(%rbx,%r13), %ymm0, %ymm0        # + left
	vaddpd   8(%rbx,%r13), %ymm0, %ymm0        # + right
	vaddpd  (%rsi,%r13), %ymm0, %ymm0          # + down
	vaddpd  (%r15,%r13), %ymm0, %ymm0          # + up
	vmulpd  %ymm15, %ymm0, %ymm0
	vmovupd %ymm0, (%r12,%r13)
	add  $32, %r13
	jmp  .Lvec

.Lscalar:
	cmp  %r14, %r13
	jae  .Lrowend
	vmovsd (%rbx,%r13), %xmm0
	vaddsd -8(%rbx,%r13), %xmm0, %xmm0
	vaddsd  8(%rbx,%r13), %xmm0, %xmm0
	vaddsd (%rsi,%r13), %xmm0, %xmm0
	vaddsd (%r15,%r13), %xmm0, %xmm0
	vmulsd %xmm15, %xmm0, %xmm0
	vmovsd %xmm0, (%r12,%r13)
	add  $8, %r13
	jmp  .Lscalar

.Lrowend:
	add  %r9, %rbx
	add  %r9, %r12
	jmp  .Lrow

.Lrowsdone:
	xchg %r10, %r11              # swap src and dst for the next phase
	dec  %r8
	jmp  .Lphase

.Ldone:
	vzeroupper
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbp
	pop  %rbx
	ret

	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
