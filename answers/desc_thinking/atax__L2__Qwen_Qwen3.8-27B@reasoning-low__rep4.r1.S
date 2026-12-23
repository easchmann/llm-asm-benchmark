.text
.globl atax

atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12   # m
    mov %rsi, %r13   # n
    mov %rdx, %r14   # A
    mov %rcx, %r15   # x
    mov %r8, %rbx    # y
    mov %r9, %rbp    # tmp

    # ===== Phase 1: tmp = A * x =====
    xorq %rax, %rax          # i = 0

.Lp1_outer:
    cmpq %r12, %rax
    jge .Lphase2

    # r10 = &A[i*n]
    movq %rax, %rdx
    imulq %r13, %rdx
    leaq (%r14, %rdx, 8), %r10

    # Initialize accumulators
    vpxor %ymm0, %ymm0, %ymm0
    xorpd %xmm3, %xmm3

    # 4-wide main loop: rdi is element offset (0, 4, 8, ...)
    movq %r13, %rcx
    andq $-4, %rcx           # rcx = n & ~3 (limit)
    xorq %rdi, %rdi         # rdi = 0

.Lp1_vec:
    cmpq %rdi, %rcx
    jge .Lp1_tail
    vmovupd (%r10, %rdi, 8), %ymm1
    vmovupd (%r15, %rdi, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdi
    jmp .Lp1_vec

.Lp1_tail:
    movq %r13, %rcx
    andq $3, %rcx            # rcx = n % 4
    je .Lp1_hsum
    movq %r13, %rdi
    subq %rcx, %rdi          # rdi = n - (n%4)
    leaq (%r10, %rdi, 8), %rdi
    leaq (%r15, %rdi, 8), %rsi
    xorq %r8, %r8
.Lp1_tail_loop:
    cmpq %r8, %rcx
    jge .Lp1_hsum
    movsd (%rdi, %r8, 8), %xmm1
    mulsd (%rsi, %r8, 8), %xmm1
    addsd %xmm1, %xmm3
    incq %r8
    jmp .Lp1_tail_loop

.Lp1_hsum:
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, (%rbp, %rax, 8)
    incq %rax
    jmp .Lp1_outer

    # ===== Phase 2: y = A^T * tmp =====
.Lphase2:
    # Zero y
    vpxor %ymm0, %ymm0, %ymm0
    movq %r13, %rcx
    andq $-4, %rcx           # rcx = n & ~3
    xorq %rax, %rax
.Lzero_vec:
    cmpq %rax, %rcx
    jge .Lzero_tail
    vmovupd %ymm0, (%rbx, %rax, 8)
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_tail:
    movq %r13, %rdx
    andq $3, %rdx
    je .Lp2_outer
    movq %r13, %rax
    subq %rdx, %rax
    xorq %rcx, %rcx
.Lzero_tail_loop:
    cmpq %rcx, %rdx
    jge .Lp2_outer
    movsd %xmm0, (%rbx, %rax, 8)
    incq %rax
    jmp .Lzero_tail_loop

    # y[j] += A[i*n+j] * tmp[i] for all i, j
.Lp2_outer:
    xorq %rax, %rax          # i = 0

.Lp2_i:
    cmpq %rax, %r12
    jge .Ldone

    # Load tmp[i] and broadcast to all lanes
    movsd (%rbp, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Row pointer: &A[i*n]
    movq %rax, %rdx
    imulq %r13, %rdx
    leaq (%r14, %rdx, 8), %rdx

    # 4-wide inner loop: rdi is element offset
    movq %r13, %rcx
    andq $-4, %rcx           # rcx = n & ~3
    xorq %rdi, %rdi

.Lp2_vec:
    cmpq %rdi, %rcx
    jge .Lp2_tail
    vmovupd (%rdx, %rdi, 8), %ymm1
    vmovupd (%rbx, %rdi, 8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx, %rdi, 8)
    addq $4, %rdi
    jmp .Lp2_vec

.Lp2_tail:
    movq %r13, %rcx
    andq $3, %rcx
    je .Lp2_next_i
    movq %r13, %rdi
    subq %rcx, %rdi
    leaq (%rdx, %rdi, 8), %rdi
    leaq (%rbx, %rdi, 8), %rsi
    xorq %r8, %r8
.Lp2_tail_loop:
    cmpq %r8, %rcx
    jge .Lp2_next_i
    movsd (%rdi, %r8, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi, %r8, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi, %r8, 8)
    incq %r8
    jmp .Lp2_tail_loop

.Lp2_next_i:
    incq %rax
    jmp .Lp2_i

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
