    .code64

    .section .rodata
    .align 32
.Lconst_0_2:
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .align 8
.Lconst_0_2s:
    .quad 0x3FC999999999999A

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r12              # tsteps
    movq %rsi, %r13              # n
    movq %rdx, %r14              # A
    movq %rcx, %r15              # B

    # r11 = n - 2 (number of interior columns per row)
    leaq -2(%r13), %r11

    # r10 = (n-2) / 8 (full AVX iterations per row)
    movq %r11, %r10
    shrq $3, %r10

    # r9 = (n-2) % 8 (scalar remainder per row)
    movq %r11, %r9
    andq $7, %r9

    # rdx = n * 8 (row stride in bytes)
    movq %r13, %rdx
    shlq $3, %rdx

    # Pre-load 0.2 constant into ymm5 for vector multiply
    vmovupd .Lconst_0_2(%rip), %ymm5

.Louter:
    testq %r12, %r12
    jle .Ldone

    # ========== Pass 1: B = 0.2 * (A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ==========
    leaq 8(%r14, %rdx, 1), %rsi        # &A[1*n + 1]  (center)
    leaq 8(%r14), %rdi                  # &A[0*n + 1]  (above)
    leaq 8(%r14, %rdx, 2), %rbx        # &A[2*n + 1]  (below)
    leaq 8(%r15, %rdx, 1), %rbp        # &B[1*n + 1]  (output)
    movq $1, %rax

.Lb_row:
    cmpq %rax, %r11
    jge .La_setup

    movq %r10, %rcx
.Lb_vec:
    testq %rcx, %rcx
    jz .Lb_scalar
    decq %rcx

    vmovupd (%rsi), %ymm0             # A[i][j  ..j+7]
    vmovupd -8(%rsi), %ymm1           # A[i][j-1..j+6]
    vmovupd 8(%rsi), %ymm2            # A[i][j+1..j+8]
    vmovupd (%rdi), %ymm3             # A[i-1][j..j+7]
    vmovupd (%rbx), %ymm4             # A[i+1][j..j+7]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp)

    addq $64, %rsi
    addq $64, %rdi
    addq $64, %rbx
    addq $64, %rbp
    jmp .Lb_vec

.Lb_scalar:
    movq %r9, %rcx
.Lb_scalar_loop:
    testq %rcx, %rcx
    jz .Lb_advance

    movsd (%rsi), %xmm0
    addsd -8(%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd (%rdi), %xmm0
    addsd (%rbx), %xmm0
    mulsd .Lconst_0_2s(%rip), %xmm0
    movsd %xmm0, (%rbp)

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rbx
    addq $8, %rbp
    decq %rcx
    jmp .Lb_scalar_loop

.Lb_advance:
    incq %rax
    addq %rdx, %rsi
    addq %rdx, %rdi
    addq %rdx, %rbx
    addq %rdx, %rbp
    jmp .Lb_row

    # ========== Pass 2: A = 0.2 * (B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ==========
.La_setup:
    leaq 8(%r15, %rdx, 1), %rsi        # &B[1*n + 1]  (center)
    leaq 8(%r15), %rdi                  # &B[0*n + 1]  (above)
    leaq 8(%r15, %rdx, 2), %rbx        # &B[2*n + 1]  (below)
    leaq 8(%r14, %rdx, 1), %rbp        # &A[1*n + 1]  (output)
    movq $1, %rax

.La_row:
    cmpq %rax, %r11
    jge .Lnext_step

    movq %r10, %rcx
.La_vec:
    testq %rcx, %rcx
    jz .La_scalar
    decq %rcx

    vmovupd (%rsi), %ymm0             # B[i][j  ..j+7]
    vmovupd -8(%rsi), %ymm1           # B[i][j-1..j+6]
    vmovupd 8(%rsi), %ymm2            # B[i][j+1..j+8]
    vmovupd (%rdi), %ymm3             # B[i-1][j..j+7]
    vmovupd (%rbx), %ymm4             # B[i+1][j..j+7]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp)

    addq $64, %rsi
    addq $64, %rdi
    addq $64, %rbx
    addq $64, %rbp
    jmp .La_vec

.La_scalar:
    movq %r9, %rcx
.La_scalar_loop:
    testq %rcx, %rcx
    jz .La_advance

    movsd (%rsi), %xmm0
    addsd -8(%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd (%rdi), %xmm0
    addsd (%rbx), %xmm0
    mulsd .Lconst_0_2s(%rip), %xmm0
    movsd %xmm0, (%rbp)

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rbx
    addq $8, %rbp
    decq %rcx
    jmp .La_scalar_loop

.La_advance:
    incq %rax
    addq %rdx, %rsi
    addq %rdx, %rdi
    addq %rdx, %rbx
    addq %rdx, %rbp
    jmp .La_row

.Lnext_step:
    decq %r12
    jmp .Louter

.Ldone:
    vzeroupper
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size jacobi2d, .-jacobi2d
