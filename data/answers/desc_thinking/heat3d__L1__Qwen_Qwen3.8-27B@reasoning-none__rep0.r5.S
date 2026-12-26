.file   "heat3d.s"
    .text
    .globl heat3d
    .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r10
    pushq   %r11
    pushq   %r9
    pushq   %r8
    pushq   %rax
    pushq   %rcx
    pushq   %rdx

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Precompute n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbp      # rbp = n*n

    # Precompute n-2 for loop bounds
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r11      # r11 = n-2 (max index for i, j, k)

    # Main time loop
    testq   %r12, %r12
    je      .Lall_done

.Ltime_loop:
    # ---- Pass 1: A -> B ----
    # B[idx] = A[idx] + 0.125*(A[i+1]-2A[i]+A[i-1]) + 0.125*(A[j+1]-2A[i]+A[j-1]) + 0.125*(A[k+1]-2A[i]+A[k-1])
    # = 0.25*A[idx] + 0.125*(sum of 6 neighbors)

    movq    $1, %r10        # i = 1

.Li_p1:
    # r10 = i
    movq    %r10, %rax
    imulq   %rbp, %rax      # rax = i * n*n

    movq    $1, %r9         # j = 1

.Lj_p1:
    # r9 = j
    movq    %r9, %rbx
    imulq   %r13, %rbx      # rbx = j*n
    addq    %rax, %rbx      # rbx = i*n*n + j*n

    movq    $1, %r8         # k = 1

.Lk_p1:
    # r8 = k, rbx = base index for (i,j,0)
    movq    %rbx, %rax
    addq    %r8, %rax       # rax = idx

    # Load center
    leaq    (%r14, %rax, 8), %r10
    movsd   (%r10), %xmm0        # xmm0 = A[idx]

    # Load neighbors
    # idx - n*n
    movq    %rax, %r10
    subq    %rbp, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm1        # xmm1 = A[idx - n*n]

    # idx + n*n
    movq    %rax, %r10
    addq    %rbp, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm2        # xmm2 = A[idx + n*n]

    # idx - n
    movq    %rax, %r10
    subq    %r13, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm3        # xmm3 = A[idx - n]

    # idx + n
    movq    %rax, %r10
    addq    %r13, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm4        # xmm4 = A[idx + n]

    # idx - 1
    movq    %rax, %r10
    subq    $1, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm5        # xmm5 = A[idx - 1]

    # idx + 1
    movq    %rax, %r10
    addq    $1, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm6        # xmm6 = A[idx + 1]

    # Sum of neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # 0.125 * sum of neighbors
    movq    $0x3FC0000000000000, %r10
    movq    %r10, %xmm7
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    movq    $0x3FE0000000000000, %r10
    movq    %r10, %xmm7
    mulsd   %xmm0, %xmm7

    # Add
    addsd   %xmm1, %xmm7

    # Store to B[idx]
    leaq    (%r15, %rax, 8), %r10
    movsd   %xmm7, (%r10)

    # Next k
    addq    $1, %r8
    cmpq    %r11, %r8
    jle     .Lk_p1

    # Next j
    addq    $1, %r9
    cmpq    %r11, %r9
    jle     .Lj_p1

    # Next i
    addq    $1, %r10
    cmpq    %r11, %r10
    jle     .Li_p1

    # ---- Pass 2: B -> A ----
    movq    $1, %r10

.Li_p2:
    movq    %r10, %rax
    imulq   %rbp, %rax      # rax = i * n*n

    movq    $1, %r9

.Lj_p2:
    movq    %r9, %rbx
    imulq   %r13, %rbx      # rbx = j*n
    addq    %rax, %rbx      # rbx = i*n*n + j*n

    movq    $1, %r8

.Lk_p2:
    movq    %rbx, %rax
    addq    %r8, %rax       # rax = idx

    # Read from B (r15)
    leaq    (%r15, %rax, 8), %r10
    movsd   (%r10), %xmm0       # xmm0 = B[idx]

    # idx - n*n
    movq    %rax, %r10
    subq    %rbp, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm1

    # idx + n*n
    movq    %rax, %r10
    addq    %rbp, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm2

    # idx - n
    movq    %rax, %r10
    subq    %r13, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm3

    # idx + n
    movq    %rax, %r10
    addq    %r13, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm4

    # idx - 1
    movq    %rax, %r10
    subq    $1, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm5

    # idx + 1
    movq    %rax, %r10
    addq    $1, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm6

    # Sum neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    movq    $0x3FC0000000000000, %r10
    movq    %r10, %xmm7
    mulsd   %xmm7, %xmm1

    movq    $0x3FE0000000000000, %r10
    movq    %r10, %xmm7
    mulsd   %xmm0, %xmm7

    addsd   %xmm1, %xmm7

    # Store to A[idx]
    leaq    (%r14, %rax, 8), %r10
    movsd   %xmm7, (%r10)

    # Next k
    addq    $1, %r8
    cmpq    %r11, %r8
    jle     .Lk_p2

    # Next j
    addq    $1, %r9
    cmpq    %r11, %r9
    jle     .Lj_p2

    # Next i
    addq    $1, %r10
    cmpq    %r11, %r10
    jle     .Li_p2

    # Next time step
    decq    %r12
    jg      .Ltime_loop

.Lall_done:
    popq    %rdx
    popq    %rcx
    popq    %rax
    popq    %r8
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size heat3d, .-heat3d
