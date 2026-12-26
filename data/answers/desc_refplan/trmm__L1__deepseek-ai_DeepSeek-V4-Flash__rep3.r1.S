    .text
    .globl trmm

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (number of full 4-element vector chunks)
    movq %rsi, %r12
    andq $-4, %r12

    # r9 = i = 0
    xorq %r9, %r9

.Lrow_loop:
    cmpq %rdi, %r9
    jge .Ldone

    # r8 = B + i * n * 8   (row i of B)
    movq %r9, %r10
    imulq %rsi, %r10
    leaq (%rcx, %r10, 8), %r8

    # k = i + 1
    leaq 1(%r9), %r11

.Lk_loop:
    cmpq %rdi, %r11
    jge .Lscale_row

    # Compute A[k][i] and keep it in rax for the column loop
    # address = A + (k*m + i) * 8
    movq %r11, %r10
    imulq %rdi, %r10        # r10 = k*m
    addq %r9, %r10          # r10 = k*m + i
    leaq (%rdx, %r10, 8), %rax

    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # r10 = &B[k][0]
    movq %r11, %r10
    imulq %rsi, %r10
    leaq (%rcx, %r10, 8), %r10

    # vector column loop: j = 0 .. r12-1
    xorl %ebx, %ebx
    cmpq %r12, %rbx
    jge .Lscalar_tail

.Lvector_loop:
    vmovupd (%r8, %rbx, 8), %ymm3
    vmovupd (%r10, %rbx, 8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvector_loop

.Lscalar_tail:
    cmpq %rsi, %rbx
    jge .Lnext_k

.Lscalar_loop:
    movsd (%r8, %rbx, 8), %xmm3
    movsd (%r10, %rbx, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    movsd %xmm3, (%r8, %rbx, 8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscalar_loop

.Lnext_k:
    incq %r11
    jmp .Lk_loop

.Lscale_row:
    # multiply row i by alpha
    xorl %ebx, %ebx
    cmpq %r12, %rbx
    jge .Lscale_scalar

.Lscale_vector:
    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vector

.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lnext_row

.Lscale_scalar_loop:
    movsd (%r8, %rbx, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    movsd %xmm3, (%r8, %rbx, 8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscale_scalar_loop

.Lnext_row:
    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
