# heat3d - 3D heat equation solver
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (double*)
#   %rcx = B (double*)
#
# Updates A and B in-place, alternating read/write between them each time step.
# Interior elements are 1 <= i,j,k <= n-2.
# Element (i,j,k) is at index (i*n + j)*n + k.

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
.LC_0125:
    .double 0.125
    .section .text

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi,  %r15        # tsteps
    movq    %rsi,  %r14        # n
    movq    %rdx,  %rbx        # A base pointer
    movq    %rcx,  %r12        # B base pointer

    # Compute strides in bytes
    # r13 = n * 8   (stride for j dimension)
    movq    %r14, %r13
    salq    $3, %r13

    # rbp = n * n * 8   (stride for i dimension)
    movq    %r14, %rbp
    imulq   %r14, %rbp
    salq    $3, %rbp

    # Load constant 0.125
    movsd   .LC_0125(%rip), %xmm7

    # Check if any work to do
    cmpq    $0, %r15
    jle     .Lheat3d_end

.Ltime_loop:
    # =========================================
    # Pass 1: Read from A, Write to B
    # =========================================
    movq    $1, %r8            # i = 1
.Li_AB:
    # Precompute i * (n*n*8)
    movq    %r8, %r11
    imulq   %rbp, %r11        # r11 = i_offset

    movq    $1, %r10           # j = 1
.Lj_AB:
    # Compute base offset for (i, j, 1):
    #   offset = i_offset + j * (n*8) + 1*8
    movq    %r10, %rax
    imulq   %r13, %rax        # rax = j * (n*8)
    addq    %r11, %rax        # rax = i_offset + j_offset
    addq    $8, %rax          # rax = base offset for k=1

    # k loop: n-2 iterations
    movq    %r14, %r9
    subq    $2, %r9           # r9 = n-2

.Lk_AB:
    # Load neighbors from A
    # Center: A[i][j][k]
    movsd   (%rbx,%rax), %xmm0
    # k+1: A[i][j][k+1]
    movsd   8(%rbx,%rax), %xmm1
    # k-1: A[i][j][k-1]
    movsd   -8(%rbx,%rax), %xmm2
    # j+1: A[i][j+1][k]
    leaq    (%rax,%r13), %r11
    movsd   (%rbx,%r11), %xmm3
    # j-1: A[i][j-1][k]
    leaq    (%rax,%r13), %r11
    subq    %r13, %r11
    movsd   (%rbx,%r11), %xmm4
    # i+1: A[i+1][j][k]
    leaq    (%rax,%rbp), %r11
    movsd   (%rbx,%r11), %xmm5
    # i-1: A[i-1][j][k]
    leaq    (%rax,%rbp), %r11
    subq    %rbp, %r11
    movsd   (%rbx,%r11), %xmm6

    # Compute Laplacian sum:
    # diff = (A[i+1][j][k] + A[i-1][j][k]
    #        + A[i][j+1][k] + A[i][j-1][k]
    #        + A[i][j][k+1] + A[i][j][k-1])
    #        - 6 * A[i][j][k]
    # result = A[i][j][k] + 0.125 * diff

    # Sum the 6 neighbors
    addsd   %xmm2, %xmm1      # xmm1 = A[i][j][k+1] + A[i][j][k-1]
    addsd   %xmm3, %xmm4      # xmm4 = A[i][j+1][k] + A[i][j-1][k]
    addsd   %xmm5, %xmm6      # xmm6 = A[i+1][j][k] + A[i-1][j][k]
    addsd   %xmm4, %xmm1      # xmm1 = k-terms + j-terms
    addsd   %xmm6, %xmm1      # xmm1 = sum of all 6 neighbors

    # Compute 6 * center
    movsd   %xmm0, %xmm4      # xmm4 = center
    addsd   %xmm0, %xmm4      # xmm4 = 2*center
    movsd   %xmm4, %xmm5      # xmm5 = 2*center
    addsd   %xmm4, %xmm5      # xmm5 = 4*center
    addsd   %xmm4, %xmm5      # xmm5 = 6*center

    # diff = sum_neighbors - 6*center
    subsd   %xmm5, %xmm1      # xmm1 = sum_neighbors - 6*center

    # result = center + 0.125 * diff
    mulsd   %xmm7, %xmm1      # xmm1 = 0.125 * diff
    addsd   %xmm0, %xmm1      # xmm1 = center + 0.125*diff

    # Store to B
    movsd   %xmm1, (%r12,%rax)

    # Advance k
    addq    $8, %rax
    decq    %r9
    jnz     .Lk_AB

    # Advance j
    addq    $1, %r10
    leaq    -2(%r14), %r11    # r11 = n-2
    cmpq    %r10, %r11
    jle     .Lj_AB

    # Advance i
    addq    $1, %r8
    leaq    -2(%r14), %r11    # r11 = n-2
    cmpq    %r8, %r11
    jle     .Li_AB

    # =========================================
    # Pass 2: Read from B, Write to A
    # =========================================
    movq    $1, %r8            # i = 1
.Li_BA:
    # Precompute i * (n*n*8)
    movq    %r8, %r11
    imulq   %rbp, %r11        # r11 = i_offset

    movq    $1, %r10           # j = 1
.Lj_BA:
    # Compute base offset for (i, j, 1):
    #   offset = i_offset + j * (n*8) + 1*8
    movq    %r10, %rax
    imulq   %r13, %rax        # rax = j * (n*8)
    addq    %r11, %rax        # rax = i_offset + j_offset
    addq    $8, %rax          # rax = base offset for k=1

    # k loop: n-2 iterations
    movq    %r14, %r9
    subq    $2, %r9           # r9 = n-2

.Lk_BA:
    # Load neighbors from B
    # Center: B[i][j][k]
    movsd   (%r12,%rax), %xmm0
    # k+1: B[i][j][k+1]
    movsd   8(%r12,%rax), %xmm1
    # k-1: B[i][j][k-1]
    movsd   -8(%r12,%rax), %xmm2
    # j+1: B[i][j+1][k]
    leaq    (%rax,%r13), %r11
    movsd   (%r12,%r11), %xmm3
    # j-1: B[i][j-1][k]
    leaq    (%rax,%r13), %r11
    subq    %r13, %r11
    movsd   (%r12,%r11), %xmm4
    # i+1: B[i+1][j][k]
    leaq    (%rax,%rbp), %r11
    movsd   (%r12,%r11), %xmm5
    # i-1: B[i-1][j][k]
    leaq    (%rax,%rbp), %r11
    subq    %rbp, %r11
    movsd   (%r12,%r11), %xmm6

    # Compute Laplacian sum
    addsd   %xmm2, %xmm1      # xmm1 = B[i][j][k+1] + B[i][j][k-1]
    addsd   %xmm3, %xmm4      # xmm4 = B[i][j+1][k] + B[i][j-1][k]
    addsd   %xmm5, %xmm6      # xmm6 = B[i+1][j][k] + B[i-1][j][k]
    addsd   %xmm4, %xmm1      # xmm1 = k-terms + j-terms
    addsd   %xmm6, %xmm1      # xmm1 = sum of all 6 neighbors

    # Compute 6 * center
    movsd   %xmm0, %xmm4      # xmm4 = center
    addsd   %xmm0, %xmm4      # xmm4 = 2*center
    movsd   %xmm4, %xmm5      # xmm5 = 2*center
    addsd   %xmm4, %xmm5      # xmm5 = 4*center
    addsd   %xmm4, %xmm5      # xmm5 = 6*center

    # diff = sum_neighbors - 6*center
    subsd   %xmm5, %xmm1      # xmm1 = sum_neighbors - 6*center

    # result = center + 0.125 * diff
    mulsd   %xmm7, %xmm1      # xmm1 = 0.125 * diff
    addsd   %xmm0, %xmm1      # xmm1 = center + 0.125*diff

    # Store to A
    movsd   %xmm1, (%rbx,%rax)

    # Advance k
    addq    $8, %rax
    decq    %r9
    jnz     .Lk_BA

    # Advance j
    addq    $1, %r10
    leaq    -2(%r14), %r11    # r11 = n-2
    cmpq    %r10, %r11
    jle     .Lj_BA

    # Advance i
    addq    $1, %r8
    leaq    -2(%r14), %r11    # r11 = n-2
    cmpq    %r8, %r11
    jle     .Li_BA

    # Next time step
    decq    %r15
    jnz     .Ltime_loop

.Lheat3d_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
