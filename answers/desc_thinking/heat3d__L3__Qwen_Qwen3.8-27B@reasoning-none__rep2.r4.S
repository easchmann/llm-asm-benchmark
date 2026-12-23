    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # n2 = n * n
    movq    %r13, %rax
    mulq    %r13
    movq    %rax, %rbx          # rbx = n^2

    # interior = n - 2
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r10          # r10 = n - 2

    # n8 = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r11          # r11 = n * 8

    # n28 = n^2 * 8
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r8           # r8 = n^2 * 8

    # Load constant 0.125
    movsd   .LC0_125(%rip), %xmm7

.Lstep_loop:
    testq   %r12, %r12
    jle     .Ldone

    decq    %r12

    # === A -> B ===
    movq    $1, %rax            # i = 1
.Li_A:
    cmpq    %r10, %rax
    ja      .Li_A_done

    movq    $1, %rcx            # j = 1
.Lj_A:
    cmpq    %r10, %rcx
    ja      .Lj_A_done

    # Compute byte offset of A[i][j][1] = (i*n^2 + j*n + 1) * 8
    # = i*r8 + j*r11 + 8
    movq    %rax, %r9
    imulq   %r8, %r9            # r9 = i * n^2 * 8
    imulq   %r11, %rcx          # rcx = j * n * 8
    addq    %rcx, %r9           # r9 = i*n^2*8 + j*n*8
    addq    $8, %r9             # r9 = offset of A[i][j][1]

    # k loop: k from 1 to n-2 (inclusive), total n-2 iterations
    movq    %r10, %rax          # rax = n-2, iteration count
.Lk_A:
    # r9 = offset of A[i][j][k] in array A
    # r9 also gives offset in array B (same layout)

    # Load center and 6 neighbors from A
    movsd   (%r14, %r9), %xmm0          # center
    movsd   -8(%r14, %r9), %xmm1        # k-1
    movsd   8(%r14, %r9), %xmm2         # k+1

    # j-1: offset r9 - n*8
    pushq   %r9
    subq    %r11, %r9
    movsd   (%r14, %r9), %xmm3
    popq    %r9

    # j+1: offset r9 + n*8
    pushq   %r9
    addq    %r11, %r9
    movsd   (%r14, %r9), %xmm4
    popq    %r9

    # i-1: offset r9 - n^2*8
    pushq   %r9
    subq    %r8, %r9
    movsd   (%r14, %r9), %xmm5
    popq    %r9

    # i+1: offset r9 + n^2*8
    pushq   %r9
    addq    %r8, %r9
    movsd   (%r14, %r9), %xmm6
    popq    %r9

    # Compute: 0.125 * (center + (k-1 - 2*center + k+1) + (j-1 - 2*center + j+1) + (i-1 - 2*center + i+1))
    # = 0.125 * (center + (k-1 + k+1 - 2*center) + (j-1 + j+1 - 2*center) + (i-1 + i+1 - 2*center))
    # = 0.125 * (center + k-1 + k+1 + j-1 + j+1 + i-1 + i+1 - 6*center)
    # Wait, that's not right. Let me re-derive.

    # For each axis: neighbor_minus - 2*center + neighbor_plus
    # Sum over 3 axes: (k-1 - 2c + k+1) + (j-1 - 2c + j+1) + (i-1 - 2c + i+1)
    # = k-1 + k+1 + j-1 + j+1 + i-1 + i+1 - 6c
    # Then add center: center + (k-1 + k+1 + j-1 + j+1 + i-1 + i+1 - 6c)
    # = k-1 + k+1 + j-1 + j+1 + i-1 + i+1 - 5c

    # So B = 0.125 * (k-1 + k+1 + j-1 + j+1 + i-1 + i+1 - 5*center)

    # Sum the 6 neighbors
    addsd   %xmm2, %xmm1        # (k-1) + (k+1)
    addsd   %xmm3, %xmm1        # + (j-1)
    addsd   %xmm4, %xmm1        # + (j+1)
    addsd   %xmm5, %xmm1        # + (i-1)
    addsd   %xmm6, %xmm1        # + (i+1)

    # Subtract 5*center
    # 5*center = 4*center + center
    movsd   %xmm0, %xmm2
    paddq   %xmm2, %xmm2        # 2*center (using integer addition, works for doubles too)
    paddq   %xmm2, %xmm2        # 4*center
    addsd   %xmm0, %xmm2        # 5*center

    subpd   %xmm2, %xmm1        # sum - 5*center

    # Multiply by 0.125
    mulsd   %xmm7, %xmm1

    # Store to B
    movsd   %xmm1, (%r15, %r9)

    # Next k
    addq    $8, %r9
    decq    %rax
    jnz     .Lk_A

.Lj_A_done:
    addq    $1, %rcx
    jmp     .Lj_A

.Li_A_done:
    addq    $1, %rax

    # === B -> A ===
    movq    $1, %rax            # i = 1
.Li_B:
    cmpq    %r10, %rax
    ja      .Li_B_done

    movq    $1, %rcx            # j = 1
.Lj_B:
    cmpq    %r10, %rcx
    ja      .Lj_B_done

    # Compute byte offset of B[i][j][1] = same as A offset
    movq    %rax, %r9
    imulq   %r8, %r9            # r9 = i * n^2 * 8
    imulq   %r11, %rcx          # rcx = j * n * 8
    addq    %rcx, %r9           # r9 = i*n^2*8 + j*n*8
    addq    $8, %r9             # r9 = offset of B[i][j][1]

    # k loop
    movq    %r10, %rax          # rax = n-2
.Lk_B:
    # r9 = offset of B[i][j][k]

    # Load center and 6 neighbors from B
    movsd   (%r15, %r9), %xmm0          # center
    movsd   -8(%r15, %r9), %xmm1        # k-1
    movsd   8(%r15, %r9), %xmm2         # k+1

    # j-1: offset r9 - n*8
    pushq   %r9
    subq    %r11, %r9
    movsd   (%r15, %r9), %xmm3
    popq    %r9

    # j+1: offset r9 + n*8
    pushq   %r9
    addq    %r11, %r9
    movsd   (%r15, %r9), %xmm4
    popq    %r9

    # i-1: offset r9 - n^2*8
    pushq   %r9
    subq    %r8, %r9
    movsd   (%r15, %r9), %xmm5
    popq    %r9

    # i+1: offset r9 + n^2*8
    pushq   %r9
    addq    %r8, %r9
    movsd   (%r15, %r9), %xmm6
    popq    %r9

    # Sum the 6 neighbors
    addsd   %xmm2, %xmm1        # (k-1) + (k+1)
    addsd   %xmm3, %xmm1        # + (j-1)
    addsd   %xmm4, %xmm1        # + (j+1)
    addsd   %xmm5, %xmm1        # + (i-1)
    addsd   %xmm6, %xmm1        # + (i+1)

    # Subtract 5*center
    movsd   %xmm0, %xmm2
    paddq   %xmm2, %xmm2        # 2*center
    paddq   %xmm2, %xmm2        # 4*center
    addsd   %xmm0, %xmm2        # 5*center

    subpd   %xmm2, %xmm1        # sum - 5*center

    # Multiply by 0.125
    mulsd   %xmm7, %xmm1

    # Store to A
    movsd   %xmm1, (%r14, %r9)

    # Next k
    addq    $8, %r9
    decq    %rax
    jnz     .Lk_B

.Lj_B_done:
    addq    $1, %rcx
    jmp     .Lj_B

.Li_B_done:
    addq    $1, %rax

    jmp     .Lstep_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0_125:
    .value 0x3FB0000000000000
