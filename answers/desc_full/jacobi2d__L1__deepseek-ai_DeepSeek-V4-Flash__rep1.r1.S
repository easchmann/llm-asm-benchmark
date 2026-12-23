    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # n must be at least 3 (interior = n-2)
    # r12 = n, r13 = tsteps, r14 = A, r15 = B
    movq    %rsi, %r12          # n
    movq    %rdi, %r13          # tsteps
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # row stride = n * 8 bytes
    leaq    (,%r12,8), %r10

    # tsteps loop
    movq    $0, %rbx            # t = 0
.Ltloop:
    cmpq    %r13, %rbx
    jge     .Ldone_tsteps

    # -----------------------------------------------------
    # Phase 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # -----------------------------------------------------
    # i = 1, initialize row pointers
    movq    %r14, %r8           # A[i-1] = A[0]
    movq    %r14, %r9           # A[i]   = A[1]
    addq    %r10, %r9
    movq    %r14, %r11          # A[i+1] = A[2]
    addq    %r10, %r11
    addq    %r10, %r11
    movq    %r15, %rcx          # B[i]   = B[1]
    addq    %r10, %rcx

    # i loop: i = 1 .. n-2
    movq    $1, %rax
.Lrow_loop_B:
    cmpq    %r12, %rax
    jge     .Ldone_rows_B

    # interior column count = n-2, start at column 1
    movq    %r12, %rsi
    subq    $2, %rsi
    xorq    %rdx, %rdx          # j index = 0 (first interior column)
    leaq    8(%r8), %r8         # A[i-1][1]
    leaq    8(%r9), %r9         # A[i][1]
    leaq    8(%r11), %r11       # A[i+1][1]
    leaq    8(%rcx), %rcx       # B[i][1]

.Lcol_loop_B:
    cmpq    %rsi, %rdx
    jge     .Ldone_cols_B

    # Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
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

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r11
    addq    $8, %rcx
    incq    %rdx
    jmp     .Lcol_loop_B
.Ldone_cols_B:

    # Move to next row: restore pointers from base
    incq    %rax
    # recompute A[i-1], A[i], A[i+1]
    movq    %rax, %rdi
    decq    %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %r8    # A[i-1]

    movq    %rax, %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %r9    # A[i]

    leaq    1(%rax), %rdi
    imulq   %r10, %rdi
    leaq    (%r14,%rdi), %r11   # A[i+1]

    movq    %rax, %rdi
    imulq   %r10, %rdi
    leaq    (%r15,%rdi), %rcx   # B[i]

    jmp     .Lrow_loop_B
.Ldone_rows_B:

    # -----------------------------------------------------
    # Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # -----------------------------------------------------
    # i = 1, initialize row pointers
    movq    %r15, %r8           # B[i-1] = B[0]
    movq    %r15, %r9           # B[i]   = B[1]
    addq    %r10, %r9
    movq    %r15, %r11          # B[i+1] = B[2]
    addq    %r10, %r11
    addq    %r10, %r11
    movq    %r14, %rcx          # A[i]   = A[1]
    addq    %r10, %rcx

    # i loop: i = 1 .. n-2
    movq    $1, %rax
.Lrow_loop_A:
    cmpq    %r12, %rax
    jge     .Ldone_rows_A

    # interior column count = n-2, start at column 1
    movq    %r12, %rsi
    subq    $2, %rsi
    xorq    %rdx, %rdx
    leaq    8(%r8), %r8         # B[i-1][1]
    leaq    8(%r9), %r9         # B[i][1]
    leaq    8(%r11), %r11       # B[i+1][1]
    leaq    8(%rcx), %rcx       # A[i][1]

.Lcol_loop_A:
    cmpq    %rsi, %rdx
    jge     .Ldone_cols_A

    # Load B[i][j], B[i][j-1], B[i][j+1], B[i+1][j], B[i-1][j]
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

    # Move to next row
    incq    %rax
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

    # Restore registers and return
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
