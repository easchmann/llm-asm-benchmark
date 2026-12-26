# heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   arg0 (rdi): tsteps
#   arg1 (rsi): n
#   arg2 (rdx): A
#   arg3 (rcx): B
#
# Available GPRs: rax, rbx, rcx, rdx, rsi, rdi, rbp, rsp,
#                 r8, r9, r10, r11, r12, r13, r14, r15
# callee-saved: rbx, rbp, r12-r15
#
# Available XMMs: xmm0-xmm15

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r10    # r10 = tsteps
    movq    %rsi, %r11    # r11 = n
    movq    %rdx, %rbx    # rbx = A pointer
    movq    %rcx, %r12    # r12 = B pointer

    # Check if tsteps == 0
    cmpq    $0, %r10
    je      .Ldone

    # inner = n - 2
    movq    %r11, %rax
    subq    $2, %rax
    movq    %rax, %r13    # r13 = inner = n-2

    # If inner <= 0, nothing to do
    cmpq    $0, %r13
    jle     .Ldone

    # n2 = n * n
    movq    %r11, %rax
    imulq   %r11, %rax
    movq    %rax, %r14    # r14 = n2

.Ltstep_loop:
    # Phase 1: compute B from A
    movq    $1, %rax      # rax = i
.Li_loop_p1:
    # i is in rax
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n2

    movq    $1, %rdx      # rdx = j
.Lj_loop_p1:
    # j is in rdx
    movq    %rdx, %r8
    imulq   %r11, %r8     # r8 = j * n
    leaq    (%rcx, %r8), %r9   # r9 = (i*n + j) * n

    movq    $1, %r8       # r8 = k
.Lk_loop_p1:
    # k is in r8
    # Compute center index: r9 + r8
    # A[i][j][k] at rbx + (r9+r8)*8
    # We'll load all 7 values

    # center idx
    movq    %r9, %rax
    addq    %r8, %rax     # rax = r9 + r8

    # &A[i][j][k]
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm1

    # &A[i+1][j][k]: idx = r9 + r14 + r8
    movq    %r9, %rcx
    addq    %r14, %rcx
    addq    %r8, %rcx
    leaq    (%rbx, %rcx, 8), %rcx
    movsd   (%rcx), %xmm2

    # &A[i-1][j][k]: idx = r9 - r14 + r8
    movq    %r9, %rdx
    subq    %r14, %rdx
    addq    %r8, %rdx
    leaq    (%rbx, %rdx, 8), %rdx
    movsd   (%rdx), %xmm3

    # &A[i][j+1][k]: idx = r9 + r11 + r8
    movq    %r9, %r10
    addq    %r11, %r10
    addq    %r8, %r10
    leaq    (%rbx, %r10, 8), %r10
    movsd   (%r10), %xmm4

    # &A[i][j-1][k]: idx = r9 - r11 + r8
    movq    %r9, %r10
    subq    %r11, %r10
    addq    %r8, %r10
    leaq    (%rbx, %r10, 8), %r10
    movsd   (%r10), %xmm5

    # &A[i][j][k+1]: idx = r9 + r8 + 1
    movq    %r9, %r10
    addq    %r8, %r10
    addq    $1, %r10
    leaq    (%rbx, %r10, 8), %r10
    movsd   (%r10), %xmm6

    # &A[i][j][k-1]: idx = r9 + r8 - 1
    movq    %r9, %r10
    addq    %r8, %r10
    subq    $1, %r10
    leaq    (%rbx, %r10, 8), %r10
    movsd   (%r10), %xmm7

    # Compute result = 0.125*(sum of 6 neighbors - 6*center) + center
    # Sum of neighbors:
    movsd   %xmm2, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8

    # 6 * center:
    movsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2    # 2*center
    movsd   %xmm2, %xmm3
    addsd   %xmm2, %xmm3    # 4*center
    addsd   %xmm2, %xmm3    # 6*center

    # diff = sum_neighbors - 6*center
    subsd   %xmm3, %xmm8

    # Multiply by 0.125
    movsd   .LC0(%rip), %xmm0
    mulsd   %xmm8, %xmm0

    # result = center + diff*0.125
    addsd   %xmm1, %xmm0

    # Store to B[i][j][k]
    # offset = (r9 + r8) * 8
    # r9 and r8 should still be valid
    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    # Increment k
    addq    $1, %r8
    cmpq    %r13, %r8
    jle     .Lk_loop_p1

    # End of k loop, increment j
    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p1

    # End of j loop, increment i
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p1

    # Phase 2: compute A from B
    movq    $1, %rax      # rax = i
.Li_loop_p2:
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n2

    movq    $1, %rdx      # rdx = j
.Lj_loop_p2:
    movq    %rdx, %r8
    imulq   %r11, %r8     # r8 = j * n
    leaq    (%rcx, %r8), %r9   # r9 = (i*n + j) * n

    movq    $1, %r8       # r8 = k
.Lk_loop_p2:
    # Read from B (r12), write to A (rbx)

    # center idx
    movq    %r9, %rax
    addq    %r8, %rax     # rax = r9 + r8

    # &B[i][j][k]
    leaq    (%r12, %rax, 8), %rax
    movsd   (%rax), %xmm1

    # &B[i+1][j][k]
    movq    %r9, %rcx
    addq    %r14, %rcx
    addq    %r8, %rcx
    leaq    (%r12, %rcx, 8), %rcx
    movsd   (%rcx), %xmm2

    # &B[i-1][j][k]
    movq    %r9, %rdx
    subq    %r14, %rdx
    addq    %r8, %rdx
    leaq    (%r12, %rdx, 8), %rdx
    movsd   (%rdx), %xmm3

    # &B[i][j+1][k]
    movq    %r9, %r10
    addq    %r11, %r10
    addq    %r8, %r10
    leaq    (%r12, %r10, 8), %r10
    movsd   (%r10), %xmm4

    # &B[i][j-1][k]
    movq    %r9, %r10
    subq    %r11, %r10
    addq    %r8, %r10
    leaq    (%r12, %r10, 8), %r10
    movsd   (%r10), %xmm5

    # &B[i][j][k+1]
    movq    %r9, %r10
    addq    %r8, %r10
    addq    $1, %r10
    leaq    (%r12, %r10, 8), %r10
    movsd   (%r10), %xmm6

    # &B[i][j][k-1]
    movq    %r9, %r10
    addq    %r8, %r10
    subq    $1, %r10
    leaq    (%r12, %r10, 8), %r10
    movsd   (%r10), %xmm7

    # Compute result
    movsd   %xmm2, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8

    movsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm2, %xmm3

    subsd   %xmm3, %xmm8

    movsd   .LC0(%rip), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm1, %xmm0

    # Store to A[i][j][k]
    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    addq    $1, %r8
    cmpq    %r13, %r8
    jle     .Lk_loop_p2

    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p2

    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p2

    # Decrement tsteps
    decq    %r10
    jne     .Ltstep_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .value 0x3FC0000000000000  # 0.125 as double
