    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Memory layout: A and B are n x n x n, last index fastest.
#   idx(i,j,k) = (i*n + j)*n + k = i*n^2 + j*n + k
#
# For each time step, two passes:
#   Pass 1: B[i][j][k] = f(A neighbors) for interior points
#   Pass 2: A[i][j][k] = f(B neighbors) for interior points
#
# f(center, neighbors) = 0.25 * center + 0.125 * (sum of 6 neighbors)
#   where center = A[i][j][k] and neighbors are the 6 adjacent points.
#   This comes from: center + 0.125*(sum of (neighbor - center) over 6 neighbors)
#   = center - 0.75*center + 0.125*sum6 = 0.25*center + 0.125*sum6

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    # Save arguments
    mov     %rdi, %r12   # r12 = tsteps
    mov     %rsi, %r13   # r13 = n
    mov     %rdx, %r14   # r14 = A
    mov     %rcx, %r15   # r15 = B

    # Compute n_sq = n * n
    mov     %r13, %rax
    mul     %r13          # rax:rdx = n*n, we only need low 64 bits
    mov     %rax, %rbx    # rbx = n_sq

    # n_minus_1 = n - 1 (loop bound: indices go from 1 to n-2, so < n-1)
    mov     %r13, %rax
    dec     %rax
    mov     %rax, %r10    # r10 = n - 1

    # Main time step loop
    test    %r12, %r12
    jle     .Ldone

    .Ltime_loop:
    # Decrement tsteps
    dec     %r12

    # === Pass 1: Compute B from A ===
    # i from 1 to n-2 (i < n-1)
    mov     $1, %r11
    .Li_loop_p1:
    cmp     %r10, %r11
    jge     .Lpass1_done

    # j from 1 to n-2
    mov     $1, %rax
    .Lj_loop_p1:
    cmp     %r10, %rax
    jge     .Lnext_i_p1

    # k from 1 to n-2
    mov     $1, %rcx
    .Lk_loop_p1:
    cmp     %r10, %rcx
    jge     .Lnext_j_p1

    # Compute center_idx = i*n_sq + j*n + k
    # r11 = i, rax = j, rcx = k
    mov     %rbx, %rdx
    imul    %r11, %rdx        # rdx = i * n_sq
    mov     %r13, %r8
    imul    %rax, %r8         # r8 = j * n
    add     %rcx, %r8         # r8 = j*n + k
    add     %rdx, %r8         # r8 = center_idx
    mov     %r8, %r9          # r9 = center_idx

    # Load 6 neighbors and center from A (r14)
    # A[i+1][j][k]: index = center_idx + n_sq
    mov     %r9, %rax
    add     %rbx, %rax
    lea     (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm1

    # A[i-1][j][k]: index = center_idx - n_sq
    mov     %r9, %rax
    sub     %rbx, %rax
    lea     (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm2

    # A[i][j+1][k]: index = center_idx + n
    mov     %r9, %rax
    add     %r13, %rax
    lea     (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm3

    # A[i][j-1][k]: index = center_idx - n
    mov     %r9, %rax
    sub     %r13, %rax
    lea     (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm4

    # A[i][j][k+1]: index = center_idx + 1
    mov     %r9, %rax
    add     $1, %rax
    lea     (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm5

    # A[i][j][k-1]: index = center_idx - 1
    mov     %r9, %rax
    sub     $1, %rax
    lea     (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm6

    # A[i][j][k]: center
    lea     (%r14, %r9, 8), %rax
    movsd   (%rax), %xmm7

    # Sum the 6 neighbors
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    # result = 0.25 * center + 0.125 * sum6
    # Load 0.25 into xmm1
    movabs  $0x3FC0000000000000, %rax
    movq    %rax, %xmm1
    mulsd   %xmm7, %xmm1

    # Load 0.125 into xmm2
    movabs  $0x3F90000000000000, %rax
    movq    %rax, %xmm2
    mulsd   %xmm6, %xmm2

    addsd   %xmm2, %xmm1

    # Store to B[center_idx]
    lea     (%r15, %r9, 8), %rax
    movsd   %xmm1, (%rax)

    inc     %rcx
    jmp     .Lk_loop_p1
    .Lnext_j_p1:
    inc     %rax
    jmp     .Lj_loop_p1
    .Lnext_i_p1:
    inc     %r11
    jmp     .Li_loop_p1
    .Lpass1_done:

    # === Pass 2: Compute A from B ===
    mov     $1, %r11
    .Li_loop_p2:
    cmp     %r10, %r11
    jge     .Lpass2_done

    mov     $1, %rax
    .Lj_loop_p2:
    cmp     %r10, %rax
    jge     .Lnext_i_p2

    mov     $1, %rcx
    .Lk_loop_p2:
    cmp     %r10, %rcx
    jge     .Lnext_j_p2

    # Compute center_idx = i*n_sq + j*n + k
    # r11 = i, rax = j, rcx = k
    mov     %rbx, %rdx
    imul    %r11, %rdx        # rdx = i * n_sq
    mov     %r13, %r8
    imul    %rax, %r8         # r8 = j * n
    add     %rcx, %r8         # r8 = j*n + k
    add     %rdx, %r8         # r8 = center_idx
    mov     %r8, %r9          # r9 = center_idx

    # Load 6 neighbors and center from B (r15)
    # B[i+1][j][k]: index = center_idx + n_sq
    mov     %r9, %rax
    add     %rbx, %rax
    lea     (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm1

    # B[i-1][j][k]: index = center_idx - n_sq
    mov     %r9, %rax
    sub     %rbx, %rax
    lea     (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm2

    # B[i][j+1][k]: index = center_idx + n
    mov     %r9, %rax
    add     %r13, %rax
    lea     (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm3

    # B[i][j-1][k]: index = center_idx - n
    mov     %r9, %rax
    sub     %r13, %rax
    lea     (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm4

    # B[i][j][k+1]: index = center_idx + 1
    mov     %r9, %rax
    add     $1, %rax
    lea     (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm5

    # B[i][j][k-1]: index = center_idx - 1
    mov     %r9, %rax
    sub     $1, %rax
    lea     (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm6

    # B[i][j][k]: center
    lea     (%r15, %r9, 8), %rax
    movsd   (%rax), %xmm7

    # Sum neighbors
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    # result = 0.25 * center + 0.125 * sum6
    # Load 0.25 into xmm1
    movabs  $0x3FC0000000000000, %rax
    movq    %rax, %xmm1
    mulsd   %xmm7, %xmm1

    # Load 0.125 into xmm2
    movabs  $0x3F90000000000000, %rax
    movq    %rax, %xmm2
    mulsd   %xmm6, %xmm2

    addsd   %xmm2, %xmm1

    # Store to A[center_idx]
    lea     (%r14, %r9, 8), %rax
    movsd   %xmm1, (%rax)

    inc     %rcx
    jmp     .Lk_loop_p2
    .Lnext_j_p2:
    inc     %rax
    jmp     .Lj_loop_p2
    .Lnext_i_p2:
    inc     %r11
    jmp     .Li_loop_p2
    .Lpass2_done:

    # Next time step
    test    %r12, %r12
    jg      .Ltime_loop

.Ldone:
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
