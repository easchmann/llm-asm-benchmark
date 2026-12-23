# heat3d: 3D heat equation solver
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Memory layout: A and B are n x n x n arrays, last index fastest:
#   element (i, j, k) is at index (i*n + j)*n + k
#
# Interior points: 1 <= i, j, k <= n-2
#
# Each step:
#   For interior points:
#     B[i,j,k] = A[i,j,k] + 0.125 * (
#       (A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]) +
#       (A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]) +
#       (A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1])
#     )
#   Then swap: A and B roles reverse for next step.

.text
.globl heat3d
.type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r10
    pushq   %r11
    pushq   %r15
    pushq   %rbx

    # Entry:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

    movq    %rdi, %r12    # r12 = tsteps
    movq    %rsi, %r13    # r13 = n
    imulq   %rsi, %r14    # r14 = n*n

    # Precompute constants
    movabs  $0x3FC0000000000000, %rax
    movq    %rax, %xmm0    # xmm0 = 0.125
    movabs  $0x4000000000000000, %rax
    movq    %rax, %xmm7    # xmm7 = 2.0

    # Check if tsteps <= 0
    testq   %r12, %r12
    jle     .Ldone

.Ltsteps_loop:
    # ============ First half: B = f(A) ============
    # i from 1 to n-2
    movq    $1, %r10       # r10 = i
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r15     # r15 = n-2

.Li_loop_1:
    # j from 1 to n-2
    movq    $1, %r11       # r11 = j

.Lj_loop_1:
    # Precompute base_ij = i * n*n + j * n
    # base_ij = r10 * r14 + r11 * r13
    movq    %r10, %rax
    imulq   %r14, %rax     # rax = i * n*n
    movq    %r11, %rbx
    imulq   %r13, %rbx     # rbx = j * n
    addq    %rbx, %rax     # rax = base_ij

    # k from 1 to n-2
    movq    $1, %r8        # r8 = k

.Lk_loop_1:
    # Compute addresses:
    # center: rax + k
    # i-1:    rax + k - n*n
    # i+1:    rax + k + n*n
    # j-1:    rax + k - n
    # j+1:    rax + k + n
    # k-1:    rax + k - 1
    # k+1:    rax + k + 1

    # Load all 7 values from A
    # A base is %rdx

    # center
    movq    %rax, %r11     # temporarily use r11 for index (we don't need j anymore in this inner iteration)
    addq    %r8, %r11      # r11 = base_ij + k = center index
    leaq    (%rdx, %r11, 8), %rax
    movsd   (%rax), %xmm2  # xmm2 = A[i,j,k]

    # i-1
    movq    %r11, %rax
    subq    %r14, %rax     # rax = center - n*n
    leaq    (%rdx, %rax, 8), %rax
    movsd   (%rax), %xmm1  # xmm1 = A[i-1,j,k]

    # i+1
    movq    %r11, %rax
    addq    %r14, %rax     # rax = center + n*n
    leaq    (%rdx, %rax, 8), %rax
    movsd   (%rax), %xmm3  # xmm3 = A[i+1,j,k]

    # j-1
    movq    %r11, %rax
    subq    %r13, %rax     # rax = center - n
    leaq    (%rdx, %rax, 8), %rax
    movsd   (%rax), %xmm4  # xmm4 = A[i,j-1,k]

    # j+1
    movq    %r11, %rax
    addq    %r13, %rax     # rax = center + n
    leaq    (%rdx, %rax, 8), %rax
    movsd   (%rax), %xmm5  # xmm5 = A[i,j+1,k]

    # k-1
    movq    %r11, %rax
    subq    $1, %rax       # rax = center - 1
    leaq    (%rdx, %rax, 8), %rax
    movsd   (%rax), %xmm6  # xmm6 = A[i,j,k-1]

    # k+1
    movq    %r11, %rax
    addq    $1, %rax       # rax = center + 1
    leaq    (%rdx, %rax, 8), %rax
    movsd   (%rax), %xmm11 # xmm11 = A[i,j,k+1]

    # Compute 2 * center
    mulsd   %xmm2, %xmm7   # xmm7 = 2.0 * A[i,j,k]

    # second_diff_i = (A[i-1,j,k] + A[i+1,j,k]) - 2*A[i,j,k]
    addsd   %xmm3, %xmm1   # xmm1 = A[i-1,j,k] + A[i+1,j,k]
    subsd   %xmm7, %xmm1   # xmm1 = second_diff_i

    # second_diff_j = (A[i,j-1,k] + A[i,j+1,k]) - 2*A[i,j,k]
    addsd   %xmm5, %xmm4   # xmm4 = A[i,j-1,k] + A[i,j+1,k]
    subsd   %xmm7, %xmm4   # xmm4 = second_diff_j

    # second_diff_k = (A[i,j,k-1] + A[i,j,k+1]) - 2*A[i,j,k]
    addsd   %xmm11, %xmm6  # xmm6 = A[i,j,k-1] + A[i,j,k+1]
    subsd   %xmm7, %xmm6   # xmm6 = second_diff_k

    # Sum all three
    addsd   %xmm4, %xmm1   # xmm1 = second_diff_i + second_diff_j
    addsd   %xmm6, %xmm1   # xmm1 = second_diff_i + second_diff_j + second_diff_k

    # Multiply by 0.125
    mulsd   %xmm0, %xmm1   # xmm1 = 0.125 * sum

    # Result = A[i,j,k] + 0.125 * sum
    addsd   %xmm1, %xmm2   # xmm2 = result

    # Store to B[i,j,k]
    movq    %r11, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   %xmm2, (%rax)

    # Increment k
    addq    $1, %r8
    cmpq    %r15, %r8
    jle     .Lk_loop_1

    # Increment j
    addq    $1, %r11
    cmpq    %r15, %r11
    jle     .Lj_loop_1

    # Increment i
    addq    $1, %r10
    cmpq    %r15, %r10
    jle     .Li_loop_1

    # ============ Second half: A = f(B) ============
    # i from 1 to n-2
    movq    $1, %r10       # r10 = i
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r15     # r15 = n-2

.Li_loop_2:
    # j from 1 to n-2
    movq    $1, %r11       # r11 = j

.Lj_loop_2:
    # Precompute base_ij = i * n*n + j * n
    movq    %r10, %rax
    imulq   %r14, %rax     # rax = i * n*n
    movq    %r11, %rbx
    imulq   %r13, %rbx     # rbx = j * n
    addq    %rbx, %rax     # rax = base_ij

    # k from 1 to n-2
    movq    $1, %r8        # r8 = k

.Lk_loop_2:
    # Compute addresses and load from B
    movq    %rax, %r11     # temporarily use r11 for index
    addq    %r8, %r11      # r11 = base_ij + k = center index
    leaq    (%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2  # xmm2 = B[i,j,k]

    # i-1
    movq    %r11, %rax
    subq    %r14, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm1  # xmm1 = B[i-1,j,k]

    # i+1
    movq    %r11, %rax
    addq    %r14, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm3  # xmm3 = B[i+1,j,k]

    # j-1
    movq    %r11, %rax
    subq    %r13, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm4  # xmm4 = B[i,j-1,k]

    # j+1
    movq    %r11, %rax
    addq    %r13, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm5  # xmm5 = B[i,j+1,k]

    # k-1
    movq    %r11, %rax
    subq    $1, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm6  # xmm6 = B[i,j,k-1]

    # k+1
    movq    %r11, %rax
    addq    $1, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm11 # xmm11 = B[i,j,k+1]

    # Compute 2 * center
    mulsd   %xmm2, %xmm7   # xmm7 = 2.0 * B[i,j,k]

    # second_diff_i
    addsd   %xmm3, %xmm1
    subsd   %xmm7, %xmm1

    # second_diff_j
    addsd   %xmm5, %xmm4
    subsd   %xmm7, %xmm4

    # second_diff_k
    addsd   %xmm11, %xmm6
    subsd   %xmm7, %xmm6

    # Sum
    addsd   %xmm4, %xmm1
    addsd   %xmm6, %xmm1

    # Multiply by 0.125
    mulsd   %xmm0, %xmm1

    # Result
    addsd   %xmm1, %xmm2

    # Store to A[i,j,k]
    movq    %r11, %rax
    leaq    (%rdx, %rax, 8), %rax
    movsd   %xmm2, (%rax)

    # Increment k
    addq    $1, %r8
    cmpq    %r15, %r8
    jle     .Lk_loop_2

    # Increment j
    addq    $1, %r11
    cmpq    %r15, %r11
    jle     .Lj_loop_2

    # Increment i
    addq    $1, %r10
    cmpq    %r15, %r10
    jle     .Li_loop_2

    # Decrement tsteps
    decq    %r12
    jg      .Ltsteps_loop

.Ldone:
    # Restore callee-saved registers
    popq    %rbx
    popq    %r15
    popq    %r11
    popq    %r10
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size heat3d, .-heat3d
