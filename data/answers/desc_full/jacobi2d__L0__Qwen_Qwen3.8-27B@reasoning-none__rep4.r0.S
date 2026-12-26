# x86-64 Linux, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Memory: A and B are n x n row-major matrices.
# Update interior elements only (1 <= i,j <= n-2).
#
# Algorithm per timestep t:
#   Pass 1: B[interior] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
#   Pass 2: A[interior] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
#
# We use scalar SSE2 double-precision arithmetic.

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Also save rsi (n) since we'll overwrite it? No, rsi is n, we keep it in r14
    # Let's set up:
    # r12 = tsteps
    # r13 = n
    # r14 = A (base pointer)
    # r15 = B (base pointer)
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Constant 0.2 in XMM0
    # 0.2 = 0x3FC999999999999A
    movsd   .LC0(%rip), %xmm0   # load 0.2

    # t = 0
    movq    $0, %r11          # t counter

.tloop:
    cmpq    %r12, %r11
    jge     .done

    # Pass 1: compute B from A
    # for i = 1 to n-2
    movq    $1, %r10          # i
    # end of i loop: i < n-1  i.e., i <= n-2
    # We'll use: compare i+1 < n, i.e., i < n-1
    # Let's compute n_minus_1 = n - 1 and loop while i < n_minus_1
    movq    %r13, %rax
    decq    %rax              # rax = n - 1

.p1_i:
    cmpq    %rax, %r10
    jge     .p2_start

    # for j = 1 to n-2
    movq    $1, %r9           # j
.p1_j:
    cmpq    %rax, %r9
    jge     .p1_i_next

    # Compute index: idx = i*n + j
    # A[i*n + j], A[i*n + j - 1], A[i*n + j + 1]
    # A[(i+1)*n + j], A[(i-1)*n + j]
    #
    # Let base = A + (i*n + j) * 8
    # We need:
    #   center = A[i*n+j]
    #   left   = A[i*n+j-1] = center - 8
    #   right  = A[i*n+j+1] = center + 8
    #   below  = A[(i+1)*n+j] = center + n*8
    #   above  = A[(i-1)*n+j] = center - n*8

    # Compute i*n
    movq    %r13, %rax
    imulq   %r10, %rax        # rax = i * n
    leaq    (%r14, %rax, 8), %rbp   # rbp = A + (i*n)*8
    leaq    (%rbp, %r9, 8), %rbx    # rbx = A + (i*n + j)*8  = base

    # Load the five values
    movsd   (%rbx), %xmm1           # center = A[i*n+j]
    movsd   -8(%rbx), %xmm2         # left
    movsd   8(%rbx), %xmm3          # right
    # below = A[(i+1)*n+j] = A[i*n+j] + n*8
    movq    %r13, %rax
    movq    %rax, %rcx
    salq    $3, %rcx               # rcx = n*8
    leaq    (%rbx, %rcx), %r8       # r8 = rbx + n*8
    movsd   (%r8), %xmm4            # below
    # above = A[(i-1)*n+j] = A[i*n+j] - n*8
    movsd   -(%rbx, %rcx), %xmm5    # above = *(rbx - n*8)

    # Sum: center + left + right + below + above
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[i*n+j]
    leaq    (%r15, %rax, 8), %rbp   # rbp = B + (i*n)*8
    leaq    (%rbp, %r9, 8), %rbx    # rbx = B + (i*n+j)*8
    movsd   %xmm1, (%rbx)

    # j++
    incq    %r9
    jmp     .p1_j
.p1_i_next:
    incq    %r10
    jmp     .p1_i

.p2_start:
    # Pass 2: compute A from B
    movq    $1, %r10          # i
    movq    %r13, %rax
    decq    %rax              # rax = n - 1

.p2_i:
    cmpq    %rax, %r10
    jge     .t_next

    movq    $1, %r9           # j
.p2_j:
    cmpq    %rax, %r9
    jge     .p2_i_next

    # Compute indices for B, store to A
    movq    %r13, %rax
    imulq   %r10, %rax        # rax = i * n
    leaq    (%r15, %rax, 8), %rbp   # rbp = B + (i*n)*8
    leaq    (%rbp, %r9, 8), %rbx    # rbx = B + (i*n+j)*8

    movsd   (%rbx), %xmm1           # center = B[i*n+j]
    movsd   -8(%rbx), %xmm2         # left
    movsd   8(%rbx), %xmm3          # right
    movq    %r13, %rax
    movq    %rax, %rcx
    salq    $3, %rcx               # rcx = n*8
    leaq    (%rbx, %rcx), %r8       # r8 = rbx + n*8
    movsd   (%r8), %xmm4            # below
    movsd   -(%rbx, %rcx), %xmm5    # above

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to A[i*n+j]
    leaq    (%r14, %rax, 8), %rbp   # rbp = A + (i*n)*8
    leaq    (%rbp, %r9, 8), %rbx    # rbx = A + (i*n+j)*8
    movsd   %xmm1, (%rbx)

    incq    %r9
    jmp     .p2_j
.p2_i_next:
    incq    %r10
    jmp     .p2_i

.t_next:
    incq    %r11
    jmp     .tloop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad   0x3FC999999999999A   # 0.2 as double

    .section .note.GNU-stack,"",@progbits
