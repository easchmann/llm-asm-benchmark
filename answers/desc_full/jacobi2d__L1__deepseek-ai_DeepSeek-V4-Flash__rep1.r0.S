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
    # We'll use:
    #   r12 = n
    #   r13 = tsteps
    #   r14 = A (base)
    #   r15 = B (base)
    movq    %rsi, %r12          # n
    movq    %rdi, %r13          # tsteps
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # We'll work with row pointers: row size = n * 8 bytes
    leaq    (,%r12,8), %r10     # row stride in bytes (n*8)

    # tsteps loop
    movq    $0, %rbx            # t = 0
.Ltloop:
    cmpq    %r13, %rbx
    jge     .Ldone_tsteps

    # -----------------------------------------------------
    # Phase 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # for i = 1 .. n-2, j = 1 .. n-2
    # -----------------------------------------------------

    # Set pointer to row 1 (skip row 0)
    movq    %r14, %r8           # ptr to row i-1 (A)
    addq    %r10, %r8           # now row 0 (as i-1 for i=1)
    movq    %r14, %r9           # ptr to row i (A)
    addq    %r10, %r9           # now row 1
    movq    %r14, %r11          # ptr to row i+1 (A)
    addq    %r10, %r11
    addq    %r10, %r11          # now row 2

    # B row pointer for i=1
    movq    %r15, %rcx
    addq    %r10, %rcx          # B row 1

    # i loop: i goes from 1 to n-2
    movq    $1, %rax            # i = 1
.Lrow_loop_B:
    cmpq    %r12, %rax
    jge     .Ldone_rows_B       # if i >= n, done

    # We need j-loop over columns 1..n-2 (inclusive)
    # number of interior columns = n-2
    movq    %r12, %rsi
    subq    $2, %rsi            # interior count (n-2)
    movq    $0, %rdx            # j offset (0-based within interior)
    leaq    8(%r8), %r8         # skip row start to column 1: points to A[i-1][1]
    leaq    8(%r9), %r9
    leaq    8(%r11), %r11
    leaq    8(%rcx), %rcx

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

    # Multiply by 0.2 and store to B[i][j]
    mulsd   .Lpoint2(%rip), %xmm0
    movsd   %xmm0, (%rcx)

    # Advance pointers by 8 bytes (one column)
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r11
    addq    $8, %rcx
    incq    %rdx
    jmp     .Lcol_loop_B
.Ldone_cols_B:

    # Move to next row
    # Adjust pointers: we added one column offset already, but rows are complicated
    # We'll just recompute row pointers for i+1 from base.
    # So restore pointers properly.
    movq    %r14, %r8           # A base
    movq    %rax, %r9
    incq    %r9                 # i+1 but we need actual row pointer (i+1)
    # actually compute i+1, i+2, i+3? Let's just recompute for next iteration
    # We will recompute row pointers at loop start for simplicity.
    # So just skip to next i by recomputing pointers.
    incq    %rax
    # recompute A[i-1], A[i], A[i+1] row pointers for new i
    movq    %r14, %r8
    movq    %rax, %rdi
    decq    %rdi                # i-1
    imulq   %r10, %rdi
    addq    %rdi, %r8           # A[i-1]
    movq    %r14, %r9
    movq    %rax, %rdi
    imulq   %r10, %rdi
    addq    %rdi, %r9           # A[i]
    movq    %r14, %r11
    movq    %rax, %rdi
    incq    %rdi                # i+1
    imulq   %r10, %rdi
    addq    %rdi, %r11          # A[i+1]
    # B row pointer for i
    movq    %r15, %rcx
    movq    %rax, %rdi
    imulq   %r10, %rdi
    addq    %rdi, %rcx

    jmp     .Lrow_loop_B
.Ldone_rows_B:

    # -----------------------------------------------------
    # Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # for i = 1 .. n-2, j = 1 .. n-2
    # -----------------------------------------------------

    # Set pointer to row 1 (skip row 0)
    movq    %r15, %r8           # B row i-1
    addq    %r10, %r8           # row 0
    movq    %r15, %r9           # B row i
    addq    %r10, %r9           # row 1
    movq    %r15, %r11          # B row i+1
    addq    %r10, %r11
    addq    %r10, %r11          # row 2

    # A row pointer for i=1
    movq    %r14, %rcx
    addq    %r10, %rcx          # A row 1

    # i loop: i goes from 1 to n-2
    movq    $1, %rax            # i = 1
.Lrow_loop_A:
    cmpq    %r12, %rax
    jge     .Ldone_rows_A

    # interior columns
    movq    %r12, %rsi
    subq    $2, %rsi
    movq    $0, %rdx
    leaq    8(%r8), %r8
    leaq    8(%r9), %r9
    leaq    8(%r11), %r11
    leaq    8(%rcx), %rcx

.Lcol_loop_A:
    cmpq    %rsi, %rdx
    jge     .Ldone_cols_A

    # Load B[i][j], B[i][j-1], B[i][j+1], B[i+1][j], B[i-1][j]
    movsd   (%r9), %xmm0
    movsd   -8(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r8), %xmm1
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

    # move to next row
    incq    %rax
    movq    %r15, %r8
    movq    %rax, %rdi
    decq    %rdi
    imulq   %r10, %rdi
    addq    %rdi, %r8
    movq    %r15, %r9
    movq    %rax, %rdi
    imulq   %r10, %rdi
    addq    %rdi, %r9
    movq    %r15, %r11
    movq    %rax, %rdi
    incq    %rdi
    imulq   %r10, %rdi
    addq    %rdi, %r11
    movq    %r14, %rcx
    movq    %rax, %rdi
    imulq   %r10, %rdi
    addq    %rdi, %rcx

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
    .size jacobi2d, .-jacobi2d
