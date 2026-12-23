    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store parameters in callee-saved registers
    movq    %rdi, %r13          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # r10 = row stride in bytes = n * 8
    leaq    (,%r12,8), %r10

    # tsteps loop
    xorq    %rbx, %rbx          # t = 0
.Ltloop:
    cmpq    %r13, %rbx
    jge     .Ldone_tsteps

    # ---------------------------------------------------------
    # Phase 1: B[i][j] = 0.2 * (A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
    # ---------------------------------------------------------
    # i = 1, set row pointers for A[i-1], A[i], A[i+1] and B[i]
    movq    %r14, %r8           # A[0]
    movq    %r14, %r9
    addq    %r10, %r9           # A[1]
    movq    %r9, %r11
    addq    %r10, %r11          # A[2]
    movq    %r15, %rcx
    addq    %r10, %rcx          # B[1]

    # i loop
    movq    $1, %rax            # i = 1
.Lrow_loop_B:
    cmpq    %r12, %rax
    jge     .Ldone_rows_B

    # columns: 1 .. n-2
    movq    %r12, %rsi
    subq    $2, %rsi            # rsi = n-2
    xorq    %rdx, %rdx          # j count

    # Advance pointers to first interior column (col 1)
    leaq    8(%r8), %r8         # A[i-1] + 1
    leaq    8(%r9), %r9         # A[i] + 1
    leaq    8(%r11), %r11       # A[i+1] + 1
    leaq    8(%rcx), %rcx       # B[i] + 1

.Lcol_loop_B:
    cmpq    %rsi, %rdx
    jge     .Ldone_cols_B

    # Compute sum
    movsd   (%r9), %xmm0        # A[i][j]
    movsd   -8(%r9), %xmm1      # A[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%r9), %xmm1       # A[i][j+1]
    addsd   %xmm1, %xmm0
    movsd   (%r11), %xmm1       # A[i+1][j]
    addsd   %xmm1, %xmm0
    movsd   (%r8), %xmm1        # A[i-1][j]
    addsd   %xmm1, %xmm0

    mulsd   .Lpoint2(%rip), %xmm0
    movsd   %xmm0, (%rcx)

    # Advance pointers and loop index
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r11
    addq    $8, %rcx
    incq    %rdx
    jmp     .Lcol_loop_B
.Ldone_cols_B:

    # Next row: need to reset pointers to start of next row (col 0)
    incq    %rax

    # Recompute row pointers for new i (without adding offsets)
    # A[i-1] = A[i-1*row_stride]
    movq    %rax, %rdi
    decq    %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %r8

    # A[i]
    movq    %rax, %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %r9

    # A[i+1]
    leaq    1(%rax), %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %r11

    # B[i]
    movq    %rax, %rdi
    imulq   %r10, %rdi
    leaq    (%r15,%rdi), %rcx

    jmp     .Lrow_loop_B
.Ldone_rows_B:

    # ---------------------------------------------------------
    # Phase 2: A[i][j] = 0.2 * (B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
    # ---------------------------------------------------------
    # i = 1, set row pointers for B[i-1], B[i], B[i+1] and A[i]
    movq    %r15, %r8           # B[0]
    movq    %r15, %r9
    addq    %r10, %r9           # B[1]
    movq    %r9, %r11
    addq    %r10, %r11          # B[2]
    movq    %r14, %rcx
    addq    %r10, %rcx          # A[1]

    movq    $1, %rax            # i = 1
.Lrow_loop_A:
    cmpq    %r12, %rax
    jge     .Ldone_rows_A

    # columns: 1 .. n-2
    movq    %r12, %rsi
    subq    $2, %rsi
    xorq    %rdx, %rdx

    # Advance to first interior column
    leaq    8(%r8), %r8
    leaq    8(%r9), %r9
    leaq    8(%r11), %r11
    leaq    8(%rcx), %rcx

.Lcol_loop_A:
    cmpq    %rsi, %rdx
    jge     .Ldone_cols_A

    movsd   (%r9), %xmm0        # B[i][j]
    movsd   -8(%r9), %xmm1      # B[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%r9), %xmm1       # B[i][j+1]
    addsd   %xmm1, %xmm0
    movsd   (%r11), %xmm1       # B[i+1][j]
    addsd   %xmm1, %xmm0
    movsd   (%r8), %xmm1        # B[i-1][j]
    addsd   %xmm1, %xmm0

    mulsd   .Lpoint2(%rip), %xmm0
    movsd   %xmm0, (%rcx)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r11
    addq    $8, %rcx
    incq    %rdx
    jmp     .Lcol_loop_A
.Ldone_cols_A:

    incq    %rax
    # Recompute row pointers for new i
    movq    %rax, %rdi
    decq    %rdi
    imulq   %r10, %rdi
    leaq    (%r15,%rdi), %r8    # B[i-1]

    movq    %rax, %rdi
    imulq   %r10, %rdi
    leaq    (%r15,%rdi), %r9    # B[i]

    leaq    1(%rax), %rdi
    imulq   %r10, %rdi
    leaq    (%r15,%rdi), %r11   # B[i+1]

    movq    %rax, %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %rcx   # A[i]

    jmp     .Lrow_loop_A
.Ldone_rows_A:

    # Next tstep
    incq    %rbx
    jmp     .Ltloop
.Ldone_tsteps:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lpoint2:
    .double 0.2

    .section .text
.Lend_jacobi2d:
    .size jacobi2d, .Lend_jacobi2d - jacobi2d
