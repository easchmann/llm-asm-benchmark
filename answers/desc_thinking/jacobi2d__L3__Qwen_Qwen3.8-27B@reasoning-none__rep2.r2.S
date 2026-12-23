# x86-64 assembly implementation of jacobi2d
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# A and B are n x n matrices stored row-major: element (i, j) is at index i*n + j.
# Only interior elements (1 <= i, j <= n-2) are updated.
# Each tstep: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
#             A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
#
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

    .text
    .globl jacobi2d
    .p2align 4

jacobi2d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Setup:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # r12 = n
    movq    %rsi, %r12

    # If n < 3, nothing to do (but problem states n >= 3)
    cmpq    $3, %r12
    jl      .Lend

    # If tsteps <= 0, nothing to do (but problem states tsteps >= 1)
    cmpq    $0, %rdi
    jle     .Lend

    # Number of interior rows and columns = n - 2
    movq    %r12, %r13
    subq    $2, %r13          # r13 = n - 2

    # Load 0.2 as a double constant: 0x3FC999999999999A
    movabs  $0x3fc999999999999a, %rax
    movq    %rax, %xmm0        # xmm0 = 0.2

.Ltsteps:
    # Phase 1: A -> B
    # For i = 1 to n-2:
    #   For j = 1 to n-2:
    #     B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])

    movq    $1, %r14           # i = 1

.Lphase1_row:
    # Compute base pointers for A rows i-1, i, i+1 and B row i
    # A + (i-1)*n
    movq    %r14, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %rbx         # rbx = A + (i-1)*n

    # A + i*n
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %r10         # r10 = A + i*n

    # A + (i+1)*n
    movq    %r14, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %r11         # r11 = A + (i+1)*n

    # B + i*n
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movq    %rax, %r9          # r9 = B + i*n

    # Column loop: j from 1 to n-2
    movq    $1, %r15           # j = 1
    movq    %r13, %rbp         # rbp = n-2 (max j)

.Lphase1_col_loop:
    # B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    #
    # Offsets from base pointers:
    # A[i][j]   = r10 + j*8
    # A[i-1][j] = rbx + j*8
    # A[i+1][j] = r11 + j*8
    # A[i][j-1] = r10 + j*8 - 8
    # A[i][j+1] = r10 + j*8 + 8

    movsd   (%r10, %r15, 8), %xmm1       # A[i][j]
    addsd   (%rbx, %r15, 8), %xmm1       # A[i-1][j]
    addsd   (%r11, %r15, 8), %xmm1       # A[i+1][j]
    addsd   -8(%r10, %r15, 8), %xmm1     # A[i][j-1]
    addsd   8(%r10, %r15, 8), %xmm1      # A[i][j+1]

    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r9, %r15, 8)        # B[i][j]

    addq    $1, %r15
    cmpq    %rbp, %r15
    jle     .Lphase1_col_loop

    addq    $1, %r14
    cmpq    %r13, %r14
    jle     .Lphase1_row

    # Phase 2: B -> A
    # For i = 1 to n-2:
    #   For j = 1 to n-2:
    #     A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])

    movq    $1, %r14           # i = 1

.Lphase2_row:
    # B + (i-1)*n
    movq    %r14, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movq    %rax, %rbx         # rbx = B + (i-1)*n

    # B + i*n
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movq    %rax, %r10         # r10 = B + i*n

    # B + (i+1)*n
    movq    %r14, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movq    %rax, %r11         # r11 = B + (i+1)*n

    # A + i*n
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    movq    %rax, %r9          # r9 = A + i*n

    movq    $1, %r15           # j = 1
    movq    %r13, %rbp         # rbp = n-2

.Lphase2_col_loop:
    # A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])

    movsd   (%r10, %r15, 8), %xmm1       # B[i][j]
    addsd   (%rbx, %r15, 8), %xmm1       # B[i-1][j]
    addsd   (%r11, %r15, 8), %xmm1       # B[i+1][j]
    addsd   -8(%r10, %r15, 8), %xmm1     # B[i][j-1]
    addsd   8(%r10, %r15, 8), %xmm1      # B[i][j+1]

    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r9, %r15, 8)        # A[i][j]

    addq    $1, %r15
    cmpq    %rbp, %r15
    jle     .Lphase2_col_loop

    addq    $1, %r14
    cmpq    %r13, %r14
    jle     .Lphase2_row

    # Decrement tsteps
    decq    %rdi
    jne     .Ltsteps

.Lend:
    # Restore registers
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
