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

    # Interior width = n-2
    leaq    -2(%r12), %rax      # %rax = n-2
    movq    %rax, %r10          # %r10 = n-2

    # Outer loop over tsteps
    xorl    %r9d, %r9d          # %r9 = tstep counter = 0

.Ltstep_loop:
    cmpq    %rbx, %r9
    jge     .Ltstep_done

    # ---- Phase 1: A -> B ----
    movq    $1, %r8             # row index i = 1

.Lrow_loop_AtoB:
    cmpq    %r12, %r8
    jge     .Lrow_done_AtoB

    # Compute pointers for this row
    movq    %r8, %rax
    imulq   %r15, %rax          # i*row_stride
    leaq    (%r13,%rax), %rcx   # A + i*row_stride (start of row)
    leaq    (%r14,%rax), %rdx   # B + i*row_stride (start of row)

    # Loop over interior columns j = 1 to n-2
    movq    $1, %rsi            # j = 1
    leaq    -2(%r12), %rdi      # %rdi = n-2 (last interior column)

.Lcol_loop_AtoB:
    cmpq    %rdi, %rsi
    jg      .Lcol_done_AtoB

    # Compute addresses
    leaq    (%rcx,%rsi,8), %rax     # A[i][j]
    leaq    (%rdx,%rsi,8), %rbp     # B[i][j]  (use %rbp as temp, will push/pop later)
    # Actually, avoid %rbp usage (it's callee-saved but we didn't save it). Use %r11 instead.
    # Let's use %r11 for B[i][j]
    movq    %rax, %r11
    movq    %rdx, %rax
    leaq    (%rax,%rsi,8), %r11     # B[i][j] in %r11

    # Load A values
    movsd   (%rax), %xmm0       # A[i][j]
    movsd   -8(%rax), %xmm1     # A[i][j-1]
    movsd   8(%rax), %xmm2      # A[i][j+1]

    # A[i-1][j]
    movq    %rcx, %rax
    subq    %r15, %rax          # A + (i-1)*row_stride
    leaq    (%rax,%rsi,8), %rax
    movsd   (%rax), %xmm3       # A[i-1][j]

    # A[i+1][j]
    movq    %rcx, %rax
    addq    %r15, %rax          # A + (i+1)*row_stride
    leaq    (%rax,%rsi,8), %rax
    movsd   (%rax), %xmm4       # A[i+1][j]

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
    cmpq    %r12, %r8
    jge     .Lrow_done_BtoA

    # Compute pointers for this row
    movq    %r8, %rax
    imulq   %r15, %rax          # i*row_stride
    leaq    (%r14,%rax), %rcx   # B + i*row_stride (start of row)
    leaq    (%r13,%rax), %rdx   # A + i*row_stride (start of row)

    # Loop over interior columns j = 1 to n-2
    movq    $1, %rsi            # j = 1
    leaq    -2(%r12), %rdi      # %rdi = n-2

.Lcol_loop_BtoA:
    cmpq    %rdi, %rsi
    jg      .Lcol_done_BtoA

    # Compute addresses
    leaq    (%rcx,%rsi,8), %rax     # B[i][j]
    leaq    (%rdx,%rsi,8), %r11     # A[i][j]

    # Load B values
    movsd   (%rax), %xmm0       # B[i][j]
    movsd   -8(%rax), %xmm1     # B[i][j-1]
    movsd   8(%rax), %xmm2      # B[i][j+1]

    # B[i-1][j]
    movq    %rcx, %rax
    subq    %r15, %rax          # B + (i-1)*row_stride
    leaq    (%rax,%rsi,8), %rax
    movsd   (%rax), %xmm3       # B[i-1][j]

    # B[i+1][j]
    movq    %rcx, %rax
    addq    %r15, %rax          # B + (i+1)*row_stride
    leaq    (%rax,%rsi,8), %rax
    movsd   (%rax), %xmm4       # B[i+1][j]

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
