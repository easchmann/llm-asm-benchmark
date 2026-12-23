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
    pushq   %r8
    pushq   %r9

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

    # Precompute byte offsets
    movq    %r11, %rax
    leaq    (,%rax,8), %r15    # r15 = n * 8
    movq    %r14, %rax
    leaq    (,%rax,8), %r9     # r9 = n2 * 8

    # Pre-compute 0.125 and 0.25 in xmm0, xmm1
    movsd   .LC0125(%rip), %xmm0   # 0.125
    movsd   .LC025(%rip), %xmm1    # 0.25

.Ltstep_loop:
    # Phase 1: compute B from A
    # i from 1 to inner
    movq    $1, %rax        # rax = i
.Li_loop_p1:
    # Compute i * n2
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * n2

    # j from 1 to inner
    movq    $1, %rdx        # rdx = j
.Lj_loop_p1:
    # Compute j * n
    movq    %rdx, %r8
    imulq   %r11, %r8       # r8 = j * n

    # Compute base element index: i*n2 + j*n
    addq    %r8, %rcx       # rcx = i*n2 + j*n

    # k from 1 to inner
    movq    $1, %r15        # r15 = k (temporarily reuse r15; save n*8 elsewhere)
    # Wait, r15 is n*8. We need a different register for k.
    # Let's use rax for k, but rax is i. We need to save i.
    # Actually, in the k loop, we don't need i separately since rcx already has i*n2 + j*n.
    # So we can use rax for k.
    movq    $1, %rax        # rax = k
.Lk_loop_p1:
    # Compute full element index: rcx + rax
    movq    %rcx, %r8
    addq    %rax, %r8       # r8 = i*n2 + j*n + k

    # Compute address of A[i][j][k]
    leaq    (%rbx, %r8, 8), %r8  # r8 = &A[i][j][k]

    # Load C = A[i][j][k]
    movsd   (%r8), %xmm2

    # Load A[i+1][j][k]: offset by n2*8 = r9
    leaq    (%r8, %r9), %rcx
    movsd   (%rcx), %xmm3

    # Load A[i-1][j][k]: offset by -n2*8
    movq    %r8, %rcx
    subq    %r9, %rcx
    movsd   (%rcx), %xmm4

    # Load A[i][j+1][k]: offset by n*8. But r15 is n*8.
    leaq    (%r8, %r15), %rcx
    movsd   (%rcx), %xmm5

    # Load A[i][j-1][k]: offset by -n*8
    movq    %r8, %rcx
    subq    %r15, %rcx
    movsd   (%rcx), %xmm6

    # Load A[i][j][k+1]: offset by 8
    leaq    8(%r8), %rcx
    movsd   (%rcx), %xmm7

    # Load A[i][j][k-1]: offset by -8
    leaq    -8(%r8), %rcx
    movsd   (%rcx), %xmm8

    # sum6 = (A+ + A-) + (Aj+ + Aj-) + (Ak+ + Ak-)
    addsd   %xmm3, %xmm4     # xmm4 = A+ + A-
    addsd   %xmm5, %xmm6     # xmm6 = Aj+ + Aj-
    addsd   %xmm7, %xmm8     # xmm8 = Ak+ + Ak-
    addsd   %xmm4, %xmm6     # xmm6 = (A++A-) + (Aj++Aj-)
    addsd   %xmm8, %xmm6     # xmm6 = sum6

    # result = 0.25*C + 0.125*sum6
    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13    # 0.125 * sum6

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14    # 0.25 * C

    addsd   %xmm14, %xmm13   # result

    # Store to B[i][j][k]
    # B has same layout, so &B[i][j][k] = &A[i][j][k] - rbx + r12
    movq    %r8, %rcx
    subq    %rbx, %rcx       # rcx = byte offset from A
    addq    %r12, %rcx       # rcx = &B[i][j][k]
    movsd   %xmm13, (%rcx)

    # Increment k
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Lk_loop_p1

    # Increment j
    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p1

    # Increment i
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p1

    # Phase 2: compute A from B
    # i from 1 to inner
    movq    $1, %rax        # rax = i
.Li_loop_p2:
    # Compute i * n2
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * n2

    # j from 1 to inner
    movq    $1, %rdx        # rdx = j
.Lj_loop_p2:
    # Compute j * n
    movq    %rdx, %r8
    imulq   %r11, %r8       # r8 = j * n

    # Compute base element index: i*n2 + j*n
    addq    %r8, %rcx       # rcx = i*n2 + j*n

    # k from 1 to inner
    movq    $1, %rax        # rax = k
.Lk_loop_p2:
    # Compute full element index: rcx + rax
    movq    %rcx, %r8
    addq    %rax, %r8       # r8 = i*n2 + j*n + k

    # Compute address of B[i][j][k]
    leaq    (%r12, %r8, 8), %r8  # r8 = &B[i][j][k]

    # Load C = B[i][j][k]
    movsd   (%r8), %xmm2

    # Load B[i+1][j][k]: offset by n2*8 = r9
    leaq    (%r8, %r9), %rcx
    movsd   (%rcx), %xmm3

    # Load B[i-1][j][k]: offset by -n2*8
    movq    %r8, %rcx
    subq    %r9, %rcx
    movsd   (%rcx), %xmm4

    # Load B[i][j+1][k]: offset by n*8
    leaq    (%r8, %r15), %rcx
    movsd   (%rcx), %xmm5

    # Load B[i][j-1][k]: offset by -n*8
    movq    %r8, %rcx
    subq    %r15, %rcx
    movsd   (%rcx), %xmm6

    # Load B[i][j][k+1]: offset by 8
    leaq    8(%r8), %rcx
    movsd   (%rcx), %xmm7

    # Load B[i][j][k-1]: offset by -8
    leaq    -8(%r8), %rcx
    movsd   (%rcx), %xmm8

    # sum6 = (B+ + B-) + (Bj+ + Bj-) + (Bk+ + Bk-)
    addsd   %xmm3, %xmm4     # xmm4 = B+ + B-
    addsd   %xmm5, %xmm6     # xmm6 = Bj+ + Bj-
    addsd   %xmm7, %xmm8     # xmm8 = Bk+ + Bk-
    addsd   %xmm4, %xmm6     # xmm6 = (B++B-) + (Bj++Bj-)
    addsd   %xmm8, %xmm6     # xmm6 = sum6

    # result = 0.25*C + 0.125*sum6
    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13    # 0.125 * sum6

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14    # 0.25 * C

    addsd   %xmm14, %xmm13   # result

    # Store to A[i][j][k]
    # &A[i][j][k] = &B[i][j][k] - r12 + rbx
    movq    %r8, %rcx
    subq    %r12, %rcx       # rcx = byte offset from B
    addq    %rbx, %rcx       # rcx = &A[i][j][k]
    movsd   %xmm13, (%rcx)

    # Increment k
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Lk_loop_p2

    # Increment j
    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p2

    # Increment i
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p2

    # Decrement tsteps
    decq    %r10
    jne     .Ltstep_loop

.Ldone:
    popq    %r9
    popq    %r8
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
