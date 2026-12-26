    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # compute n-2 (inner loop count)
    leaq  -2(%rsi), %r8          # r8 = n-2  (number of inner elements in each row)
    # compute row stride in bytes: n * 8
    leaq  (, %rsi, 8), %r9       # r9 = n * 8 bytes
    # compute offset for (i,j): i*n + j => element stride in doubles

    # number of rows to update: n-2 (index 1 .. n-2)
    leaq  -2(%rsi), %r10         # r10 = n-2

    # Precompute pointers to first inner row/col
    # A_inner_start = A + n + 1   (row 1, col 1)
    leaq  1(%rsi), %rax
    leaq  (%rdx, %rax, 8), %r11  # r11 = A + (n+1)*8
    leaq  (%rcx, %rax, 8), %r12  # r12 = B + (n+1)*8

    # loop over tsteps
    xorl  %r13d, %r13d           # tstep counter = 0
tstep_loop:
    cmpq  %r13, %rdi
    jge   .Ltstep_body
    jmp   .Ldone

.Ltstep_body:
    # -------------------------------------------------------
    # Phase 1: B[i][j] = 0.2*(A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1] + A[i][j])
    # -------------------------------------------------------
    movq  %r11, %rax             # current A row pointer (inner start)
    movq  %r12, %rbx             # current B row pointer (inner start)
    movq  %r10, %rcx             # row counter = n-2
.row_loop_B:
    # Process row: for j = 1 .. n-2 (inclusive)
    # Initialize column index
    xorl  %r14d, %r14d
.col_loop_B:
    # compute address of A[i][j] and neighbors
    # We'll use pointer arithmetic: 
    # base = rax (start of row i, col 1) and j offset = r14*8
    leaq  (%rax, %r14, 8), %rdx      # &A[i][j]
    leaq  -8(%rdx), %rsi             # &A[i][j-1]
    leaq  8(%rdx), %rdi              # &A[i][j+1]
    leaq  -8(%rax, %r14, 8), %r8     # &A[i-1][j] = current row - row_stride + j*8
    # actually compute properly:
    movq  %rdx, %r8
    subq  %r9, %r8                   # &A[i-1][j]
    movq  %rdx, %r9tmp               # but r9 used for stride, so store separately
    # We'll use another reg
    # Better to use r8 for up, r15 for down
    movq  %rdx, %r15
    addq  %r9, %r15                  # &A[i+1][j]

    # Load values
    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vmovsd (%r8), %xmm2
    vmovsd (%r15), %xmm3
    vmovsd (%rdx), %xmm4

    # sum all five
    vaddsd %xmm0, %xmm1, %xmm5
    vaddsd %xmm2, %xmm3, %xmm6
    vaddsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5

    # multiply by 0.2
    movsd .Ltwo, %xmm0
    mulsd  %xmm0, %xmm5

    # store to B[i][j]
    leaq  (%rbx, %r14, 8), %rdx      # &B[i][j]
    vmovsd %xmm5, (%rdx)

    incq  %r14
    cmpq  %r8, %r14
    jl    .col_loop_B

    # next row: advance A and B pointers by row_stride
    addq  %r9, %rax
    addq  %r9, %rbx
    decq  %rcx
    jnz   .row_loop_B

    # -------------------------------------------------------
    # Phase 2: A[i][j] = 0.2*(B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1] + B[i][j])
    # -------------------------------------------------------
    movq  %r12, %rax             # current B row pointer (inner start)
    movq  %r11, %rbx             # current A row pointer (inner start)
    movq  %r10, %rcx             # row counter
.row_loop_A:
    xorl  %r14d, %r14d
.col_loop_A:
    leaq  (%rax, %r14, 8), %rdx      # &B[i][j]
    leaq  -8(%rdx), %rsi             # left
    leaq  8(%rdx), %rdi              # right
    movq  %rdx, %r8
    subq  %r9, %r8                   # up
    movq  %rdx, %r15
    addq  %r9, %r15                  # down

    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vmovsd (%r8), %xmm2
    vmovsd (%r15), %xmm3
    vmovsd (%rdx), %xmm4

    vaddsd %xmm0, %xmm1, %xmm5
    vaddsd %xmm2, %xmm3, %xmm6
    vaddsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5

    movsd .Ltwo, %xmm0
    mulsd  %xmm0, %xmm5

    leaq  (%rbx, %r14, 8), %rdx
    vmovsd %xmm5, (%rdx)

    incq  %r14
    cmpq  %r8, %r14
    jl    .col_loop_A

    addq  %r9, %rax
    addq  %r9, %rbx
    decq  %rcx
    jnz   .row_loop_A

    incq  %r13
    jmp   tstep_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %r11
    popq  %rbx
    popq  %rbp
    ret

.section .rodata
.Ltwo:
    .double 0.2
