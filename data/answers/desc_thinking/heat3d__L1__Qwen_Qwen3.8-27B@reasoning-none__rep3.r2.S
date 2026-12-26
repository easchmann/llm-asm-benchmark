# heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   arg0 (rdi): tsteps
#   arg1 (rsi): n
#   arg2 (rdx): A
#   arg3 (rcx): B
#
# callee-saved: rbx, rbp, r12-r15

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

    # Pre-compute 0.125 and 0.25 in xmm0, xmm1
    movsd   .LC0125(%rip), %xmm0   # 0.125
    movsd   .LC025(%rip), %xmm1    # 0.25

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
    # Compute center pointer
    movq    %r9, %rax
    addq    %r8, %rax     # rax = linear index
    leaq    (%rbx, %rax, 8), %rax   # rax = &A[i][j][k]
    movsd   (%rax), %xmm2           # xmm2 = C

    # A[i+1][j][k]
    leaq    (%rax, %r14, 8), %r15   # &A[i+1][j][k]
    movsd   (%r15), %xmm3           # A+

    # A[i-1][j][k]
    movq    %rax, %r15
    subq    %r14, %r15
    leaq    (%rbx, %r15, 8), %r15   # &A[i-1][j][k]
    movsd   (%r15), %xmm4           # A-

    # A[i][j+1][k]
    leaq    (%rax, %r11, 8), %r15   # &A[i][j+1][k]
    movsd   (%r15), %xmm5           # Aj+

    # A[i][j-1][k]
    movq    %rax, %r15
    subq    %r11, %r15
    leaq    (%rbx, %r15, 8), %r15   # &A[i][j-1][k]
    movsd   (%r15), %xmm6           # Aj-

    # A[i][j][k+1]
    leaq    (%rax, $8), %r15        # &A[i][j][k+1]
    movsd   (%r15), %xmm7           # Ak+

    # A[i][j][k-1]
    leaq    (%rax, -$8), %r15       # &A[i][j][k-1]
    movsd   (%r15), %xmm8           # Ak-

    # sum6 = A+ + A- + Aj+ + Aj- + Ak+ + Ak-
    addsd   %xmm3, %xmm4     # A- + A+
    addsd   %xmm5, %xmm6     # Aj- + Aj+
    addsd   %xmm7, %xmm8     # Ak- + Ak+
    addsd   %xmm4, %xmm6     # (A-+A+) + (Aj-+Aj+)
    addsd   %xmm8, %xmm6     # sum6 in xmm6

    # result = 0.25*C + 0.125*sum6
    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13    # 0.125 * sum6

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14    # 0.25 * C

    addsd   %xmm14, %xmm13   # result

    # Store to B
    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax, 8), %rax
    movsd   %xmm13, (%rax)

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
    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax, 8), %rax   # rax = &B[i][j][k]
    
    movsd   (%rax), %xmm2    # C
    leaq    (%rax, %r14, 8), %r15
    movsd   (%r15), %xmm3    # B+
    movq    %rax, %r15
    subq    %r14, %r15
    leaq    (%r12, %r15, 8), %r15
    movsd   (%r15), %xmm4    # B-
    leaq    (%rax, %r11, 8), %r15
    movsd   (%r15), %xmm5    # Bj+
    movq    %rax, %r15
    subq    %r11, %r15
    leaq    (%r12, %r15, 8), %r15
    movsd   (%r15), %xmm6    # Bj-
    leaq    (%rax, $8), %r15
    movsd   (%r15), %xmm7    # Bk+
    leaq    (%rax, -$8), %r15
    movsd   (%r15), %xmm8    # Bk-

    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm6
    addsd   %xmm8, %xmm6

    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14

    addsd   %xmm14, %xmm13

    movq    %r9, %rax
    addq    %r8, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   %xmm13, (%rax)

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
.LC0125:
    .value 0x3FC0000000000000  # 0.125
.LC025:
    .value 0x3FD0000000000000  # 0.25

    .section .text
