    .text
    .globl jacobi2d
jacobi2d:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save arguments
    movq %rdi, %r12          // tsteps
    movq %rsi, %r13          // n
    movq %rdx, %r14          // A
    movq %rcx, %r15          // B

    // row stride in bytes = n * 8
    movq %r13, %rbp
    shlq $3, %rbp

    // max_i = n - 2
    movq %r13, %r11
    subq $2, %r11

    // broadcast 0.2 into all lanes of ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    // t = 0
    xorl %ebx, %ebx

.Louter:
    cmpq %r12, %rbx
    jge .Lend

    // Pass 1: B[i][j] from A
    // Initialize pointers for i = 1
    // rsi = A (row i-1), r8 = A+stride (row i), r9 = A+2*stride (row i+1)
    // rdi = B+stride (row i output)
    movq %r14, %rsi
    leaq (%r14,%rbp), %r8
    leaq (%r8,%rbp), %r9
    leaq (%r15,%rbp), %rdi

    movq $1, %r10            // i = 1
    cmpq %r11, %r10
    jg .Lpass2_setup         // (should not happen for n>=3)

.Lpass1_i_loop:
    // max_j = n - 2
    movq %r13, %rdx
    subq $2, %rdx

    movq $1, %rcx            // j = 1
    cmpq %rdx, %rcx
    jg .Lpass1_next_i        // skip row if no interior columns

.Lpass1_j_loop:
    // Try vector chunk of 4
    leaq 3(%rcx), %rax       // rax = j+3
    cmpq %rdx, %rax
    jg .Lpass1_j_scalar

    // Load five stencil values (unaligned)
    vmovupd (%r8,%rcx,8), %ymm0    // A[i][j]
    vmovupd -8(%r8,%rcx,8), %ymm1  // A[i][j-1]
    vmovupd 8(%r8,%rcx,8), %ymm2   // A[i][j+1]
    vmovupd (%rsi,%rcx,8), %ymm3   // A[i-1][j]
    vmovupd (%r9,%rcx,8), %ymm4    // A[i+1][j]

    // Sum and scale
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    // Store 4 elements to B
    vmovupd %ymm0, (%rdi,%rcx,8)

    addq $4, %rcx
    jmp .Lpass1_j_loop

.Lpass1_j_scalar:
    // Scalar processing for the remaining one element
    vmovsd (%r8,%rcx,8), %xmm0
    vaddsd -8(%r8,%rcx,8), %xmm0, %xmm0
    vaddsd 8(%r8,%rcx,8), %xmm0, %xmm0
    vaddsd (%rsi,%rcx,8), %xmm0, %xmm0
    vaddsd (%r9,%rcx,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)

    incq %rcx
    cmpq %rdx, %rcx
    jle .Lpass1_j_loop

.Lpass1_next_i:
    // Advance all row pointers
    addq %rbp, %rsi
    addq %rbp, %r8
    addq %rbp, %r9
    addq %rbp, %rdi
    incq %r10
    cmpq %r11, %r10
    jle .Lpass1_i_loop

    // Pass 2: A[i][j] from B
.Lpass2_setup:
    // Initialize pointers for i = 1
    // rsi = B (row i-1), r8 = B+stride (row i), r9 = B+2*stride (row i+1)
    // rdi = A+stride (row i output)
    movq %r15, %rsi
    leaq (%r15,%rbp), %r8
    leaq (%r8,%rbp), %r9
    leaq (%r14,%rbp), %rdi

    movq $1, %r10            // i = 1
    cmpq %r11, %r10
    jg .Louter_inc

.Lpass2_i_loop:
    movq %r13, %rdx
    subq $2, %rdx            // max_j = n-2
    movq $1, %rcx
    cmpq %rdx, %rcx
    jg .Lpass2_next_i

.Lpass2_j_loop:
    leaq 3(%rcx), %rax
    cmpq %rdx, %rax
    jg .Lpass2_j_scalar

    // Vector chunk of 4
    vmovupd (%r8,%rcx,8), %ymm0    // B[i][j]
    vmovupd -8(%r8,%rcx,8), %ymm1  // B[i][j-1]
    vmovupd 8(%r8,%rcx,8), %ymm2   // B[i][j+1]
    vmovupd (%rsi,%rcx,8), %ymm3   // B[i-1][j]
    vmovupd (%r9,%rcx,8), %ymm4    // B[i+1][j]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%rcx,8)   // store to A

    addq $4, %rcx
    jmp .Lpass2_j_loop

.Lpass2_j_scalar:
    vmovsd (%r8,%rcx,8), %xmm0
    vaddsd -8(%r8,%rcx,8), %xmm0, %xmm0
    vaddsd 8(%r8,%rcx,8), %xmm0, %xmm0
    vaddsd (%rsi,%rcx,8), %xmm0, %xmm0
    vaddsd (%r9,%rcx,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)

    incq %rcx
    cmpq %rdx, %rcx
    jle .Lpass2_j_loop

.Lpass2_next_i:
    addq %rbp, %rsi
    addq %rbp, %r8
    addq %rbp, %r9
    addq %rbp, %rdi
    incq %r10
    cmpq %r11, %r10
    jle .Lpass2_i_loop

.Louter_inc:
    incq %rbx
    jmp .Louter

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
.LC0:
    .double 0.2
