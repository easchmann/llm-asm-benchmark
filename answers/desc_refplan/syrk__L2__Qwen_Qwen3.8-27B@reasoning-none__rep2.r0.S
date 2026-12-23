    .globl syrk
    .text
    .type syrk, @function
syrk:
    # n in rdi, m in rsi, C in rdx, A in rcx
    # alpha in xmm0, beta in xmm1
    pushq %rbx
    movq %rsi, %rbx
    andq $-4, %rbx          # rbx = m & -4

    movq %rdx, %r12         # r12 = C base
    movq %rcx, %r13         # r13 = A base
    movq %rdi, %r14         # r14 = n
    movq %rsi, %r15         # r15 = m

    # r9 = C row i pointer, starts at C
    leaq (%r12), %r9
    # rdx = i
    xorl %edx, %edx
    # r8 = A row i pointer, starts at A
    leaq (%r13), %r8

.loop_i:
    cmpq %rdx, %r14
    jge .done
    # r11 = j
    xorl %r11d, %r11d
    # r10 = A row j pointer, starts at A
    leaq (%r13), %r10

.loop_j:
    cmpq %r11, %rdx
    jg .end_j
    # Compute dot product of row i and row j of A
    # A[i][k] at r8 + 8k, A[j][k] at r10 + 8k

    # Vector part
    vpxorq %ymm2, %ymm2, %ymm2
    xorl %eax, %eax         # k = 0
    movq %rbx, %rcx         # limit = rbx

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
    # Reduce ymm2 to scalar dot product in xmm3
    vmovapd %xmm2, %xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm3, %xmm4, %xmm3
    vshufpd $0x1, %xmm3, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    # xmm3 = dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd 8*(%r11, %r9, 1), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, 8*(%r11, %r9, 1)

    # Advance r10 by 8*m
    leaq 8*(%r15), %rax
    addq %rax, %r10
    addq $1, %r11
    jmp .loop_j

.end_j:
    # Advance r9 by 8*n, r8 by 8*m, i++
    leaq 8*(%r14), %rax
    addq %rax, %r9
    leaq 8*(%r15), %rax
    addq %rax, %r8
    addq $1, %rdx
    jmp .loop_i

.done:
    popq %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
