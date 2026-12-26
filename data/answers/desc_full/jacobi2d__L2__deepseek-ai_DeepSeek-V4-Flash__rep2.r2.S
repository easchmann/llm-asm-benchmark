    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rsi, %r14          # n
    movq    %rdi, %r13          # tsteps
    leaq    -2(%r14), %r15      # interior size = n-2

    # Precompute row stride in bytes: n * 8
    leaq    (%r14,%r14,8), %r12

    # Offset to interior (1,1): index = 1*n + 1 => bytes = (n+1)*8
    leaq    8(%r14,%r14,8), %rax
    addq    %rax, %rdx          # A_interior
    addq    %rax, %rcx          # B_interior

    # Outer loop over tsteps
.Lstep_loop:
    # ---- Pass 1: compute B from A ----
    movq    %rdx, %rsi          # ptrA
    movq    %rcx, %rdi          # ptrB
    movq    %r15, %rbx          # row count

.Lpass1_row:
    movq    %r15, %r8           # col count
.Lpass1_col:
    # Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   (%rsi,%r12), %xmm3   # A[i+1][j]
    movsd   (%rsi,%r12,2), %xmm4 # A[i-1][j] (since we go backwards)

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lzero_twenty(%rip), %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r8
    jnz     .Lpass1_col

    # Skip to next row: interior ends after n-2 columns, but we've done n-2 iterations.
    # We need to add row_stride - (n-2)*8 to get to the next interior row.
    leaq    -16(%r14), %rax      # (n-2) columns
    shlq    $3, %rax             # *8
    subq    %rax, %rsi
    addq    %r12, %rsi
    subq    %rax, %rdi
    addq    %r12, %rdi
    decq    %rbx
    jnz     .Lpass1_row

    # ---- Pass 2: compute A from B ----
    movq    %rcx, %rsi          # ptrB
    movq    %rdx, %rdi          # ptrA
    movq    %r15, %rbx

.Lpass2_row:
    movq    %r15, %r8
.Lpass2_col:
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   (%rsi,%r12), %xmm3
    movsd   (%rsi,%r12,2), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lzero_twenty(%rip), %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r8
    jnz     .Lpass2_col

    leaq    -16(%r14), %rax
    shlq    $3, %rax
    subq    %rax, %rsi
    addq    %r12, %rsi
    subq    %rax, %rdi
    addq    %r12, %rdi
    decq    %rbx
    jnz     .Lpass2_row

    decq    %r13
    jnz     .Lstep_loop

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.Lzero_twenty:
    .double 0.2

# Use .size with explicit label subtraction after the function
.Lfunc_end_jacobi2d:
    .size jacobi2d, .Lfunc_end_jacobi2d - jacobi2d
