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
    subq    $40, %rsp

    movq    %rsi, %r14          # n
    leaq    -2(%r14), %r15      # interior size = n-2
    imulq   %r15, %r15          # interior row count (n-2) * (n-2)
    movq    %rdi, %r13          # tsteps

    # Precompute strides
    leaq    (%r14,%r14,8), %r12 # n * 8 bytes (row stride)
    leaq    -16(%r14), %r11     # n - 2, for row offset

    # Offset to interior: row = 1, col = 1
    leaq    (%r14,8), %rax      # (1)*n*8
    addq    $8, %rax            # + 8  => offset to (1,1)
    addq    %rax, %rdx          # A_interior
    addq    %rax, %rcx          # B_interior

    xorl    %r10d, %r10d        # step counter

.Lstep_loop:
    # ---- First pass: compute B from A ----
    movq    %rdx, %rsi          # ptrA = A_interior
    movq    %rcx, %rdi          # ptrB = B_interior
    movq    %r15, %r8           # interior count

.Lpass1_row:
    xorl    %r9d, %r9d          # j = 0
.Lpass1_col:
    # Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    movsd   (%rsi), %xmm0       # A[i][j]
    movsd   -8(%rsi), %xmm1     # A[i][j-1]
    movsd   8(%rsi), %xmm2      # A[i][j+1]
    addq    %r12, %rsi
    movsd   (%rsi), %xmm3       # A[i+1][j]
    subq    %r12, %rsi
    subq    %r12, %rsi
    movsd   (%rsi), %xmm4       # A[i-1][j]
    addq    %r12, %rsi

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Ltwo, %xmm5       # load 0.2 constant from memory
    # Actually we need to multiply by 0.2, so put that in xmm5
    # first load and scale
    movsd   .Lzero_twenty, %xmm5
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdi)      # B[i][j]

    addq    $8, %rsi
    addq    $8, %rdi
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lpass1_col

    addq    %r12, %rsi          # skip boundary? Actually start next row interior: +8 already, plus row stride
    subq    $8, %rsi            # adjust: we had extra +8 from last col increment
    addq    %r12, %rdi
    subq    $8, %rdi
    decq    %r8
    jnz     .Lpass1_row

    # ---- Second pass: compute A from B ----
    movq    %rcx, %rsi          # ptrB = B_interior
    movq    %rdx, %rdi          # ptrA = A_interior
    movq    %r15, %r8

.Lpass2_row:
    xorl    %r9d, %r9d
.Lpass2_col:
    movsd   (%rsi), %xmm0       # B[i][j]
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    addq    %r12, %rsi
    movsd   (%rsi), %xmm3
    subq    %r12, %rsi
    subq    %r12, %rsi
    movsd   (%rsi), %xmm4
    addq    %r12, %rsi

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    movsd   .Lzero_twenty, %xmm5
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lpass2_col

    addq    %r12, %rsi
    subq    $8, %rsi
    addq    %r12, %rdi
    subq    $8, %rdi
    decq    %r8
    jnz     .Lpass2_row

    addq    $1, %r10
    cmpq    %r13, %r10
    jl      .Lstep_loop

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.Lzero_twenty:
    .double 0.2
.Ltwo:
    .long   2
.size jacobi2d, .-jacobi2d
