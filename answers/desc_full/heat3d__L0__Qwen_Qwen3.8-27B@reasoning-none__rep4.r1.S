# GNU assembler, AT&T syntax, x86-64 Linux
# void heat3d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

    movq    %rdi, %r14        # r14 = tsteps
    movq    %rsi, %r15        # r15 = n
    movq    %rdx, %r12        # r12 = A base pointer
    movq    %rcx, %r13        # r13 = B base pointer

    # Precompute n*n
    movq    %r15, %rax
    imulq   %r15, %rax
    movq    %rax, %rbp        # rbp = n*n

    # Precompute n-1
    movq    %r15, %rbx
    subq    $1, %rbx          # rbx = n-1

    # Load constants as doubles into memory via movq
    # 0.125 = 0x3FC0000000000000
    # 0.25  = 0x3FE0000000000000

    # Time loop: t = 0 to tsteps-1
    xorq    %rax, %rax        # t = 0

.L_t_loop:
    cmpq    %r14, %rax
    jge     .L_t_end

    # ===== Pass 1: Compute B from A =====
    movq    $1, %rcx          # i = 1

.L_i1:
    cmpq    %rbx, %rcx        # if i >= n-1, done
    jge     .L_i1_end

    # base_i = i * n*n
    movq    %rcx, %rax
    imulq   %rbp, %rax        # rax = i * n*n

    movq    $1, %rdx          # j = 1

.L_j1:
    cmpq    %rbx, %rdx        # if j >= n-1, done
    jge     .L_j1_end

    # base_ij = i*n*n + j*n
    movq    %rdx, %rsi
    imulq   %r15, %rsi        # rsi = j * n
    addq    %rax, %rsi        # rsi = i*n*n + j*n

    movq    $1, %r8           # k = 1

.L_k1:
    cmpq    %rbx, %r8         # if k >= n-1, done
    jge     .L_k1_end

    # center_index = base_ij + k
    movq    %r8, %rax
    addq    %rsi, %rax        # rax = center index

    # Load A[center]
    leaq    (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm0     # xmm0 = A[i,j,k]

    # Load A[i+1,j,k]: center + n*n
    movq    %rax, %rsi
    addq    %rbp, %rsi
    leaq    (%r12, %rsi, 8), %rdi
    movsd   (%rdi), %xmm1     # xmm1 = A[i+1,j,k]

    # Load A[i-1,j,k]: center - n*n
    movq    %rax, %rsi
    subq    %rbp, %rsi
    leaq    (%r12, %rsi, 8), %rdi
    movsd   (%rdi), %xmm2     # xmm2 = A[i-1,j,k]

    # Load A[i,j+1,k]: center + n
    movq    %rax, %rsi
    addq    %r15, %rsi
    leaq    (%r12, %rsi, 8), %rdi
    movsd   (%rdi), %xmm3     # xmm3 = A[i,j+1,k]

    # Load A[i,j-1,k]: center - n
    movq    %rax, %rsi
    subq    %r15, %rsi
    leaq    (%r12, %rsi, 8), %rdi
    movsd   (%rdi), %xmm4     # xmm4 = A[i,j-1,k]

    # Load A[i,j,k+1]: center + 1
    movq    %rax, %rsi
    addq    $1, %rsi
    leaq    (%r12, %rsi, 8), %rdi
    movsd   (%rdi), %xmm5     # xmm5 = A[i,j,k+1]

    # Load A[i,j,k-1]: center - 1
    movq    %rax, %rsi
    subq    $1, %rsi
    leaq    (%r12, %rsi, 8), %rdi
    movsd   (%rdi), %xmm6     # xmm6 = A[i,j,k-1]

    # Sum the 6 neighbors
    addsd   %xmm1, %xmm2      # xmm2 = A[i+1] + A[i-1]
    addsd   %xmm3, %xmm4      # xmm4 = A[i,j+1] + A[i,j-1]
    addsd   %xmm5, %xmm6      # xmm6 = A[i,j,k+1] + A[i,j,k-1]
    addsd   %xmm2, %xmm4      # xmm4 = (i+1)+(i-1)+(j+1)+(j-1)
    addsd   %xmm4, %xmm6      # xmm6 = sum of all 6 neighbors
    movsd   %xmm6, %xmm7      # xmm7 = sum6

    # 0.125 * sum6
    movq    $0x3fc0000000000000, %r8
    movq    %r8, %xmm1
    mulsd   %xmm7, %xmm1      # xmm1 = 0.125 * sum6

    # 0.25 * center
    movq    $0x3fe0000000000000, %r8
    movq    %r8, %xmm2
    mulsd   %xmm0, %xmm2      # xmm2 = 0.25 * A[i,j,k]

    addsd   %xmm1, %xmm2      # xmm2 = result

    # Store to B[center]
    leaq    (%r13, %rax, 8), %rdi
    movsd   %xmm2, (%rdi)

    # k++
    addq    $1, %r8
    jmp     .L_k1

.L_k1_end:
    # j++
    addq    $1, %rdx
    jmp     .L_j1

.L_j1_end:
    # i++
    addq    $1, %rcx
    jmp     .L_i1

.L_i1_end:

    # ===== Pass 2: Compute A from B =====
    movq    $1, %rcx          # i = 1

.L_i2:
    cmpq    %rbx, %rcx
    jge     .L_i2_end

    movq    %rcx, %rax
    imulq   %rbp, %rax        # rax = i * n*n

    movq    $1, %rdx          # j = 1

.L_j2:
    cmpq    %rbx, %rdx
    jge     .L_j2_end

    movq    %rdx, %rsi
    imulq   %r15, %rsi        # rsi = j * n
    addq    %rax, %rsi        # rsi = base_ij

    movq    $1, %r8           # k = 1

.L_k2:
    cmpq    %rbx, %r8
    jge     .L_k2_end

    movq    %r8, %rax
    addq    %rsi, %rax        # rax = center index

    # Load B[center]
    leaq    (%r13, %rax, 8), %rdi
    movsd   (%rdi), %xmm0     # xmm0 = B[i,j,k]

    # Load B[i+1,j,k]
    movq    %rax, %rsi
    addq    %rbp, %rsi
    leaq    (%r13, %rsi, 8), %rdi
    movsd   (%rdi), %xmm1

    # Load B[i-1,j,k]
    movq    %rax, %rsi
    subq    %rbp, %rsi
    leaq    (%r13, %rsi, 8), %rdi
    movsd   (%rdi), %xmm2

    # Load B[i,j+1,k]
    movq    %rax, %rsi
    addq    %r15, %rsi
    leaq    (%r13, %rsi, 8), %rdi
    movsd   (%rdi), %xmm3

    # Load B[i,j-1,k]
    movq    %rax, %rsi
    subq    %r15, %rsi
    leaq    (%r13, %rsi, 8), %rdi
    movsd   (%rdi), %xmm4

    # Load B[i,j,k+1]
    movq    %rax, %rsi
    addq    $1, %rsi
    leaq    (%r13, %rsi, 8), %rdi
    movsd   (%rdi), %xmm5

    # Load B[i,j,k-1]
    movq    %rax, %rsi
    subq    $1, %rsi
    leaq    (%r13, %rsi, 8), %rdi
    movsd   (%rdi), %xmm6

    # Sum the 6 neighbors
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm6, %xmm7

    # 0.125 * sum6
    movq    $0x3fc0000000000000, %r8
    movq    %r8, %xmm1
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    movq    $0x3fe0000000000000, %r8
    movq    %r8, %xmm2
    mulsd   %xmm0, %xmm2

    addsd   %xmm1, %xmm2

    # Store to A[center]
    leaq    (%r12, %rax, 8), %rdi
    movsd   %xmm2, (%rdi)

    # k++
    addq    $1, %r8
    jmp     .L_k2

.L_k2_end:
    # j++
    addq    $1, %rdx
    jmp     .L_j2

.L_j2_end:
    # i++
    addq    $1, %rcx
    jmp     .L_i2

.L_i2_end:

    # t++
    addq    $1, %rax
    jmp     .L_t_loop

.L_t_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
