    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %edi = tsteps (32-bit)
    # %esi = n (32-bit)
    # %rdx = A
    # %rcx = B

    # Zero-extend tsteps and n to 64-bit
    movslq  %edi, %rdi
    movslq  %esi, %rsi

    # Save parameters in callee-saved registers
    movq    %rdi, %rbx          # %rbx = tsteps
    movq    %rsi, %r12          # %r12 = n
    movq    %rdx, %r13          # %r13 = A base
    movq    %rcx, %r14          # %r14 = B base

    # Compute row_stride = n * 8
    leaq    (, %r12, 8), %r15   # %r15 = row_stride

    # Constant 0.2 in scalar register
    movq    $0x3FC999999999999A, %rax   # double 0.2 (IEEE 754)
    movq    %rax, %xmm15

    # Interior width = n-2 (keep in %r10)
    leaq    -2(%r12), %r10      # %r10 = n-2

    # Outer loop over tsteps
    xorl    %r9d, %r9d          # %r9 = tstep counter = 0

.Ltstep_loop:
    cmpq    %rbx, %r9
    jge     .Ltstep_done

    # ---- Phase 1: A -> B ----
    movq    $1, %r8             # row index i = 1

.Lrow_loop_AtoB:
    cmpq    %r10, %r8
    jg      .Lrow_done_AtoB

    # Compute base pointers for this row
    movq    %r8, %rax
    imulq   %r15, %rax          # i*row_stride
    movq    %r13, %rcx
    addq    %rax, %rcx          # %rcx = A + i*row_stride (start of row)
    movq    %r14, %rdx
    addq    %rax, %rdx          # %rdx = B + i*row_stride (start of row)

    # Loop over interior columns j = 1 to n-2
    movq    $1, %rsi            # j = 1

.Lcol_loop_AtoB:
    cmpq    %r10, %rsi
    jg      .Lcol_done_AtoB

    # Compute absolute addresses
    # A[i][j] = A_base + i*row_stride + j*8
    leaq    (%rcx,%rsi,8), %rax     # %rax = A[i][j]
    # B[i][j] = B_base + i*row_stride + j*8
    leaq    (%rdx,%rsi,8), %r11     # %r11 = B[i][j]

    # Load A[i][j], A[i][j-1], A[i][j+1]
    movsd   (%rax), %xmm0       # A[i][j]
    movsd   -8(%rax), %xmm1     # A[i][j-1]
    movsd   8(%rax), %xmm2      # A[i][j+1]

    # Load A[i-1][j]
    movq    %rax, %rdi
    subq    %r15, %rdi          # address of A[i-1][j]
    movsd   (%rdi), %xmm3

    # Load A[i+1][j]
    movq    %rax, %rdi
    addq    %r15, %rdi          # address of A[i+1][j]
    movsd   (%rdi), %xmm4

    # Sum and multiply by 0.2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    # Store to B[i][j]
    movsd   %xmm0, (%r11)

    incq    %rsi
    jmp     .Lcol_loop_AtoB

.Lcol_done_AtoB:
    incq    %r8
    jmp     .Lrow_loop_AtoB

.Lrow_done_AtoB:

    # ---- Phase 2: B -> A ----
    movq    $1, %r8             # row index i = 1

.Lrow_loop_BtoA:
    cmpq    %r10, %r8
    jg      .Lrow_done_BtoA

    # Compute base pointers for this row
    movq    %r8, %rax
    imulq   %r15, %rax          # i*row_stride
    movq    %r14, %rcx
    addq    %rax, %rcx          # %rcx = B + i*row_stride (start of row)
    movq    %r13, %rdx
    addq    %rax, %rdx          # %rdx = A + i*row_stride (start of row)

    # Loop over interior columns j = 1 to n-2
    movq    $1, %rsi            # j = 1

.Lcol_loop_BtoA:
    cmpq    %r10, %rsi
    jg      .Lcol_done_BtoA

    # Compute absolute addresses
    leaq    (%rcx,%rsi,8), %rax     # %rax = B[i][j]
    leaq    (%rdx,%rsi,8), %r11     # %r11 = A[i][j]

    # Load B[i][j], B[i][j-1], B[i][j+1]
    movsd   (%rax), %xmm0       # B[i][j]
    movsd   -8(%rax), %xmm1     # B[i][j-1]
    movsd   8(%rax), %xmm2      # B[i][j+1]

    # Load B[i-1][j]
    movq    %rax, %rdi
    subq    %r15, %rdi          # address of B[i-1][j]
    movsd   (%rdi), %xmm3

    # Load B[i+1][j]
    movq    %rax, %rdi
    addq    %r15, %rdi          # address of B[i+1][j]
    movsd   (%rdi), %xmm4

    # Sum and multiply by 0.2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    # Store to A[i][j]
    movsd   %xmm0, (%r11)

    incq    %rsi
    jmp     .Lcol_loop_BtoA

.Lcol_done_BtoA:
    incq    %r8
    jmp     .Lrow_loop_BtoA

.Lrow_done_BtoA:

    # Increment tstep counter
    incq    %r9
    jmp     .Ltstep_loop

.Ltstep_done:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
