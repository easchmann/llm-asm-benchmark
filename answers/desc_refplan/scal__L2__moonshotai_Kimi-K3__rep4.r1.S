<|open|>tools<|sep|><|open|>call tool="computer" index="1"<|sep|><|open|>argument key="command" type="string"<|sep|>cat > scal.S << 'EOF'
	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, rsi = x, xmm0 = a
	vbroadcastsd	%xmm0, %ymm0		# broadcast a into all 4 lanes of ymm0
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4: end of vector part
	xorl	%ecx, %ecx			# i = 0

	testq	%rax, %rax
	je	.Ltail				# n < 4: skip vector loop

	.p2align 4
.Lvec:						# while (i < n & -4)
	vmovupd	(%rsi,%rcx,8), %ymm1		#   load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		#   multiply by a
	vmovupd	%ymm1, (%rsi,%rcx,8)		#   store back
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvec

.Ltail:
	cmpq	%rdi, %rcx
	jge	.Ldone				# no remainder if n % 4 == 0

	.p2align 4
.Ltail_loop:					# while (i < n)
	vmovsd	(%rsi,%rcx,8), %xmm1		#   load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		#   multiply by a
	vmovsd	%xmm1, (%rsi,%rcx,8)		#   store back
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
	.section .note.GNU-stack,"",@progbits
EOF
echo "=== written ==="
grep -n "vbroadcastsd\|vmovddup" scal.S
echo "=== attempt assemble ==="
which gcc as cc 2>/dev/null
(gcc -c scal.S -o /tmp/scal.o && echo "BUILD OK") || echo "assembler not available in this environment"<|close|>argument<|sep|><|close|>call<|sep|><|close|>tools<|sep|><|close|>message<|sep|>
