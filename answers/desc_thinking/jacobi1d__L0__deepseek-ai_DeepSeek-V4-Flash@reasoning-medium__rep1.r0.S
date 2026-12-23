# x86-64 assembly implementation of jacobi1d
# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V calling convention, AT&T syntax
# Uses AVX/AVX2 (no AVX-512)

.section .rodata
.align 8
.L_1_3:
    .double 0.3333333333333333   # 1/3

.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move parameters to callee-saved registers
    movq %rdi, %r12      # r12 = tsteps
    movq %rsi, %r13      # r13 = n
    movq %rdx, %r14      # r14 = A
    movq %rcx, %r15      # r15 = B

    # Interior length = n - 2
    leaq -2(%r13), %r8   # r8 = n-2

    # Broadcast 1/3 into ymm3, also sets xmm3
    vbroadcastsd .L_1_3(%rip), %ymm3

    # If tsteps <= 0, nothing to do
    testq %r12, %r12
    jle .Lend

.Louter:
    # ================= Compute B from A =================
    movq $1, %r9         # i = 1
    leaq -5(%r13), %r10  # vector limit = n-5
    cmpq %r10, %r9
    jg .Lscalar_B

.Lvector_B:
    # Process 4 consecutive i values: i, i+1, i+2, i+3
    leaq -1(%r9), %r11
    leaq (%r14, %r11, 8), %r11   # &A[i-1]
    vmovupd (%r11), %ymm0        # A[i-1..i+2]
    vmovupd 8(%r11), %ymm1       # A[i..i+3]
    vmovupd 16(%r11), %ymm2      # A[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0   # (sum) / 3.0
    leaq (%r15, %r9, 8), %r11    # &B[i]
    vmovupd %ymm0, (%r11)

    addq $4, %r9
    cmpq %r10, %r9
    jle .Lvector_B

.Lscalar_B:
    cmpq %r8, %r9
    jg .L_B_done

.Lscalar_B_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    leaq -1(%r9), %r11
    leaq (%r14, %r11, 8), %r11   # &A[i-1]
    vmovsd (%r11), %xmm0
    vmovsd 8(%r11), %xmm1
    vmovsd 16(%r11), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0   # / 3.0
    leaq (%r15, %r9, 8), %r11    # &B[i]
    vmovsd %xmm0, (%r11)

    incq %r9
    cmpq %r8, %r9
    jle .Lscalar_B_loop

.L_B_done:
    # ================= Compute A from B =================
    movq $1, %r9         # i = 1
    leaq -5(%r13), %r10  # vector limit = n-5
    cmpq %r10, %r9
    jg .Lscalar_A

.Lvector_A:
    # Process 4 consecutive i values: i, i+1, i+2, i+3
    leaq -1(%r9), %r11
    leaq (%r15, %r11, 8), %r11   # &B[i-1]
    vmovupd (%r11), %ymm0        # B[i-1..i+2]
    vmovupd 8(%r11), %ymm1       # B[i..i+3]
    vmovupd 16(%r11), %ymm2      # B[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0   # (sum) / 3.0
    leaq (%r14, %r9, 8), %r11    # &A[i]
    vmovupd %ymm0, (%r11)

    addq $4, %r9
    cmpq %r10, %r9
    jle .Lvector_A

.Lscalar_A:
    cmpq %r8, %r9
    jg .L_A_done

.Lscalar_A_loop:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    leaq -1(%r9), %r11
    leaq (%r15, %r11, 8), %r11   # &B[i-1]
    vmovsd (%r11), %xmm0
    vmovsd 8(%r11), %xmm1
    vmovsd 16(%r11), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0   # / 3.0
    leaq (%r14, %r9, 8), %r11    # &A[i]
    vmovsd %xmm0, (%r11)

    incq %r9
    cmpq %r8, %r9
    jle .Lscalar_A_loop

.L_A_done:
    decq %r12
    jg .Louter

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size jacobi1d, .-jacobi1d
