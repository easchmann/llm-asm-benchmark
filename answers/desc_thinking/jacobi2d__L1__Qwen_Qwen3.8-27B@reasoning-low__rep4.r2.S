    .section .rodata
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdx, %r12              # r12 = A
    movq %rcx, %r13              # r13 = B
    movq %rsi, %r14              # r14 = n
    imulq $8, %rsi, %r15        # r15 = 8*n
    movq %rdi, %r11              # r11 = tsteps

    vbroadcastsd .LC0(%rip), %ymm5

    leaq -1(%r14), %r8          # r8 = n-1 (row loop end)

.Ltime_loop:
    # Phase 1: B = 0.2 * (A neighbors)
    movl $1, %r10d
.Lrow1:
    cmpq %r8, %r10
    jge .Lend_row1

    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r12, %rax), %rax     # rax = &A[i][0]
    leaq 8(%rax, %r15), %rcx    # rcx = &A[i+1][1]
    leaq 16(%rax), %rdi         # rdi = &A[i][2]
    leaq 8(%rax), %r9          # r9  = &A[i][1]
    movq %rax, %rbx              # rbx = &A[i][0]
    leaq (%r13, %rax), %rsi    # rsi = &B[i][0]
    addq $8, %rsi                # rsi = &B[i][1]
    leaq 8(%rbx), %rax         # rax = &A[i][1]
    subq %r15, %rax             # rax = &A[i-1][1]

    leaq -2(%r14), %rdx        # rdx = n-2

    cmpq $8, %rdx
    jl .Lscalar1
.Lvec1:
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vmovupd (%r9),  %ymm2
    vmovupd (%rdi), %ymm3
    vmovupd (%rcx), %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $64, %rax
    addq $64, %rbx
    addq $64, %r9
    addq $64, %rdi
    addq $64, %rcx
    addq $64, %rsi
    subq $8, %rdx
    cmpq $8, %rdx
    jge .Lvec1
.Lscalar1:
    testq %rdx, %rdx
    jz .Lnext_row1
.Lscalar_loop1:
    movsd (%rax), %xmm0
    addsd (%rbx), %xmm0
    addsd (%r9),  %xmm0
    addsd (%rdi), %xmm0
    addsd (%rcx), %xmm0
    mulsd .LC0(%rip), %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rax
    addq $8, %rbx
    addq $8, %r9
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rsi
    decq %rdx
    jnz .Lscalar_loop1
.Lnext_row1:
    incq %r10
    jmp .Lrow1
.Lend_row1:

    # Phase 2: A = 0.2 * (B neighbors)
    xchgq %r12, %r13

    movl $1, %r10d
.Lrow2:
    cmpq %r8, %r10
    jge .Lend_row2

    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r12, %rax), %rax     # rax = &B[i][0]
    leaq 8(%rax, %r15), %rcx    # rcx = &B[i+1][1]
    leaq 16(%rax), %rdi         # rdi = &B[i][2]
    leaq 8(%rax), %r9          # r9  = &B[i][1]
    movq %rax, %rbx              # rbx = &B[i][0]
    leaq (%r13, %rax), %rsi    # rsi = &A[i][0]
    addq $8, %rsi                # rsi = &A[i][1]
    leaq 8(%rbx), %rax         # rax = &B[i][1]
    subq %r15, %rax             # rax = &B[i-1][1]

    leaq -2(%r14), %rdx        # rdx = n-2

    cmpq $8, %rdx
    jl .Lscalar2
.Lvec2:
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vmovupd (%r9),  %ymm2
    vmovupd (%rdi), %ymm3
    vmovupd (%rcx), %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $64, %rax
    addq $64, %rbx
    addq $64, %r9
    addq $64, %rdi
    addq $64, %rcx
    addq $64, %rsi
    subq $8, %rdx
    cmpq $8, %rdx
    jge .Lvec2
.Lscalar2:
    testq %rdx, %rdx
    jz .Lnext_row2
.Lscalar_loop2:
    movsd (%rax), %xmm0
    addsd (%rbx), %xmm0
    addsd (%r9),  %xmm0
    addsd (%rdi), %xmm0
    addsd (%rcx), %xmm0
    mulsd .LC0(%rip), %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rax
    addq $8, %rbx
    addq $8, %r9
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rsi
    decq %rdx
    jnz .Lscalar_loop2
.Lnext_row2:
    incq %r10
    jmp .Lrow2
.Lend_row2:

    xchgq %r12, %r13

    decq %r11
    jnz .Ltime_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size jacobi2d, .-jacobi2d
