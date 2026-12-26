	.text
	.globl jacobi2d
	.type  jacobi2d, @function

.section .rodata
	.align 8
.Lhalf:
	.long 1065353216   # 0.2

	.text
jacobi2d:
	push   %rbx
	push   %r12
	push   %r13
	push   %r14

	vmovsd  .Lhalf(%rip), %xmm0
	vbroadcastsd  %xmm0, %ymm15

	# rdi = 2*tsteps, rdx=A, rcx=B, rsi=n
	sall   %rdi, $1

.Lhalf_step:
	cmpq   $0, %rdi
	jle    .Ldone

	# row_stride = 8*n
	mov    %rsi, %rax
	sall   %rax, $3
	mov    %rax, %r13

	# n-1
	dec    %rsi
	mov    %rsi, %r11

	# Row pointers for i=1
	mov    %rdx, %rbx                  # src row 0
	leaq   (%rdx, %r13, 1), %r12       # src row 1
	leaq   (%rdx, %r13, 2), %r14       # src row 2
	leaq   (%rcx, %r13, 1), %r15       # dst row 1

	mov    $1, %r8   # i = 1

.Lrow_loop:
	cmpq   %r11, %r8
	jge    .Lnext_half

	mov    $1, %r9   # j = 1

	# vec_end = 1 + ((n-2) & -4)  where n is original n = r11+1
	mov    %r11, %rax
	addq   $1, %rax   # n
	subq   $2, %rax   # n-2
	andq   $-4, %rax
	addq   $1, %rax
	mov    %rax, %r10  # vec_end

.Lvec_loop:
	cmpq   %r10, %r9
	jge    .Lscalar_part

	mov    %r9, %rax
	sall   %rax, $3   # 8*j

	vmovupd  (%r12, %rax, 1), %ymm0   # centre
	vmovupd  (%rbx, %rax, 1), %ymm1   # up
	vmovupd  (%r14, %rax, 1), %ymm2   # down
	vmovupd  -8(%r12, %rax, 1), %ymm3 # left
	vmovupd  8(%r12, %rax, 1), %ymm4  # right

	vaddpd   %ymm1, %ymm0, %ymm0
	vaddpd   %ymm2, %ymm0, %ymm0
	vaddpd   %ymm3, %ymm0, %ymm0
	vaddpd   %ymm4, %ymm0, %ymm0
	vmulpd   %ymm15, %ymm0, %ymm0
	vmovupd  %ymm0, (%r15, %rax, 1)

	addq   $4, %r9
	jmp    .Lvec_loop

.Lscalar_part:
.Lscalar_loop:
	cmpq   %r11, %r9
	jge    .Lrow_advance

	mov    %r9, %rax
	sall   %rax, $3   # 8*j

	vmovsd   (%r12, %rax, 1), %xmm0
	vmovsd   (%rbx, %rax, 1), %xmm1
	vmovsd   (%r14, %rax, 1), %xmm2
	vmovsd   -8(%r12, %rax, 1), %xmm3
	vmovsd   8(%r12, %rax, 1), %xmm4

	vaddsd   %xmm1, %xmm0, %xmm0
	vaddsd   %xmm2, %xmm0, %xmm0
	vaddsd   %xmm3, %xmm0, %xmm0
	vaddsd   %xmm4, %xmm0, %xmm0
	vmulsd   .Lhalf(%rip), %xmm0, %xmm0
	vmovsd   %xmm0, (%r15, %rax, 1)

	addq   $1, %r9
	jmp    .Lscalar_loop

.Lrow_advance:
	addq   %r13, %rbx
	addq   %r13, %r12
	addq   %r13, %r14
	addq   %r13, %r15
	addq   $1, %r8
	jmp    .Lrow_loop

.Lnext_half:
	xchg   %rdx, %rcx
	decq   %rdi
	jmp    .Lhalf_step

.Ldone:
	vzeroupper
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	ret

	.size jacobi2d, .-jacobi2d
