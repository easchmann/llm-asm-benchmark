    .globl syrk
    .text
    .type syrk, @function
syrk:
    # n in rdi, m in rsi, C in rdx, A in rcx
    # alpha in xmm0, beta in xmm1

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up
    movq %rsi, %rbx          # rbx = m & -4
    andq $-4, %rbx

    movq %rdi, %r14          # r14 = n
    movq %rsi, %r15          # r15 = m
    movq %rdx, %r12          # r12 = C base
    movq %rcx, %r13          # r13 = A base

    # rdx = i
    xorl %edx, %edx
    # r14 = n (already set)
    # r9 = C row i pointer
    movq %r12, %r9
    # r8 = A row i pointer
    movq %r13, %r8

.loop_i:
    cmpq %rdx, %r14
    jge .done

    # r11 = j
    xorl %r11d, %r11d
    # r10 = A row j pointer
    movq %r13, %r10

    # r9 points to C row i

.loop_j:
    cmpq %r11, %rdx
    jg .end_j

    # Compute dot product of A[i][k] and A[j][k] for k = 0..m-1
    # A[i] at r8, A[j] at r10

    # Vector part: process 4 at a time up to rbx elements
    vpxorpd %ymm2, %ymm2, %ymm2

    movq %rbx, %rcx          # limit for vector part
    xorl %eax, %eax          # k = 0

.vloop:
    cmpq %rcx, %rax
    jge .vdone
    vmovupd 8*(%rax, %r8, 1), %ymm3
    vmovupd 8*(%rax, %r10, 1), %ymm4
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    addq $4, %rax
    jmp .vloop

.vdone:
    # Reduce ymm2 to a scalar in xmm3
    # ymm2 has 4 doubles: [d0, d1, d2, d3]
    # We need d0 + d1 + d2 + d3
    # Move upper 128 bits to xmm4
    vextractf128 $1, %ymm2, %xmm4
    # Add upper to lower
    vaddpd %xmm4, %xmm2, %xmm2
    # Now xmm2 has [d0+d2, d1+d3]
    # Shuffle to combine
    vshufpd $0x1, %xmm2, %xmm2, %xmm4
    # xmm4 = [d1+d3, d0+d2, d1+d3, d0+d2]
    vaddpd %xmm2, %xmm4, %xmm2
    # xmm2 = [d0+d1+d2+d3, d0+d1+d2+d3, ...]
    # Move to xmm3
    vmovsd %xmm2, %xmm3

    # Now handle scalar tail: k = rbx to m-1
    movq %rbx, %rax          # rax = start of scalar tail
    cmpq %r15, %rax
    jge .scalardone

.scalartail:
    vmovsd 8*(%rax, %r8, 1), %xmm4
    vmovsd 8*(%rax, %r10, 1), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    addq $1, %rax
    cmpq %r15, %rax
    jl .scalartail

.scalardone:
    # xmm3 = dot product d

    # C[i][j] = beta * C[i][j] + alpha * d
    # C[i][j] is at r9 + 8*j
    leaq 8*(%r11, %r9, 1), %rax
    vmovsd (%rax), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmulsd %xmm0, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)

    # Advance r10 by 8*m (next row j)
    leaq 8*(%r15), %rax
    addq %rax, %r10
    addq $1, %r11
    jmp .loop_j

.end_j:
    # Advance r9 by 8*n (next row i of C)
    leaq 8*(%r14), %rax
    addq %rax, %r9
    # Advance r8 by 8*m (next row i of A)
    leaq 8*(%r15), %rax
    addq %rax, %r8
    addq $1, %rdx
    jmp .loop_i

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
