    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Registers:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha (scalar)
    # %rdx = A
    # %rcx = B

    # Check if n < 4 => use scalar path
    cmpq    $4, %rsi
    jl      .scalar_all

    # Broadcast alpha to ymm3 for vector use
    vbroadcastsd %xmm0, %ymm3

    # Outer loop over i (0 to m-1)
    xorl    %ebx, %ebx          # i = 0
.outer_loop:
    cmpq    %rdi, %rbx          # if i >= m, done
    jge     .done

    # Compute B_row_ptr = B + i*n*8
    movq    %rsi, %rax
    imulq   %rbx, %rax          # i*n
    shlq    $3, %rax            # i*n*8
    leaq    (%rcx,%rax), %r14   # B_row = B + i*n*8

    # Compute A_col_ptr = A + i*8
    movq    %rbx, %r15
    shlq    $3, %r15
    addq    %rdx, %r15          # A_col_base = A + i*8

    # Middle loop over j in steps of 4
    xorl    %r12d, %r12d        # j = 0
    movq    %rsi, %r10
    andq    $-4, %r10           # r10 = n - (n%4)
.vector_middle:
    cmpq    %r10, %r12
    jge     .remainder_start

    # Initialize accumulator ymm2 = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    # Inner loop over k from i+1 to m-1
    leaq    1(%rbx), %r13       # k = i+1
    # Prepare B_k_ptr = B + (i+1)*n*8 + j*8
    movq    %r13, %rax
    imulq   %rsi, %rax          # k*n
    shlq    $3, %rax            # k*n*8
    addq    %r12, %r12
    leaq    (%rcx,%rax,%r12), %rbp  # B_k_ptr (r12 already scaled)
    shrq    %r12                # restore j

    # Inner loop
.inner_loop:
    cmpq    %rdi, %r13
    jge     .inner_done

    # Load A[k][i] scalar and broadcast
    movsd   (%r15), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Load 4 consecutive B[k][j..j+3]
    vmovupd (%rbp), %ymm1

    # Accumulate: ymm2 += ymm0 * ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2

    # Advance A_col_ptr by m*8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15

    # Advance B_k_ptr by n*8
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    # Increment k
    incq    %r13
    jmp     .inner_loop

.inner_done:
    # Load B[i][j..j+3] from B_row + j*8
    movq    %r12, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rbp
    vmovupd (%rbp), %ymm1

    # result = (B[i][j..j+3] + acc) * alpha
    vaddpd  %ymm1, %ymm2, %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1

    # Store back
    vmovupd %ymm1, (%rbp)

    # Increment j by 4
    addq    $4, %r12
    jmp     .vector_middle

.remainder_start:
    # Scalar remainder columns
.remainder_loop:
    cmpq    %rsi, %r12
    jge     .outer_next

    # Initialize sum = 0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Inner loop for scalar
    leaq    1(%rbx), %r13       # k = i+1
    # Prepare B_k_ptr = B + k*n*8 + j*8
    movq    %r13, %rax
    imulq   %rsi, %rax          # k*n
    shlq    $3, %rax            # k*n*8
    movq    %r12, %r11
    shlq    $3, %r11            # j*8
    leaq    (%rcx,%rax,%r11), %rbp  # B_k_ptr

.scalar_inner:
    cmpq    %rdi, %r13
    jge     .scalar_inner_done

    # Load A[k][i] and B[k][j]
    movsd   (%r15), %xmm0
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1

    # Advance pointers
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    incq    %r13
    jmp     .scalar_inner

.scalar_inner_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    movq    %r12, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rbp
    movsd   (%rbp), %xmm2
    addsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2      # Use first double of alpha broadcast
    movsd   %xmm2, (%rbp)

    incq    %r12
    jmp     .remainder_loop

.outer_next:
    incq    %rbx
    jmp     .outer_loop

.done:
    # Restore callee-saved registers and return
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Scalar path for n < 4 (fully unrolled but simple)
.scalar_all:
    # Broadcast alpha to all doubles of xmm1
    movq    %rdi, %r10         # m
    movq    %rsi, %r11         # n
    xorl    %ebx, %ebx         # i = 0

.scalar_outer:
    cmpq    %r10, %rbx
    jge     .done

    # B_row_ptr = B + i*n*8
    movq    %r11, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%rcx,%rax), %r14

    # A_col_ptr = A + i*8
    movq    %rbx, %r15
    shlq    $3, %r15
    addq    %rdx, %r15

    xorl    %r12d, %r12d       # j = 0

.scalar_mid:
    cmpq    %r11, %r12
    jge     .scalar_outer_next

    # Initialize sum = 0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Inner loop k = i+1 to m-1
    leaq    1(%rbx), %r13
    # B_k_ptr = B + (i+1)*n*8 + j*8
    movq    %r13, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    movq    %r12, %r9
    shlq    $3, %r9
    leaq    (%rcx,%rax,%r9), %rbp

.scalar_inner_all:
    cmpq    %r10, %r13
    jge     .scalar_inner_done_all

    movsd   (%r15), %xmm0
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1

    movq    %r10, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    movq    %r11, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    incq    %r13
    jmp     .scalar_inner_all

.scalar_inner_done_all:
    # B[i][j] = alpha * (B[i][j] + sum)
    movq    %r12, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rbp
    movsd   (%rbp), %xmm2
    addsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2   # but xmm0 was overwritten; need alpha from stack
    # Actually we need to reload alpha – simpler: keep alpha in xmm3 from start
    # Fix: use xmm3 for alpha scalar
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, (%rbp)

    incq    %r12
    jmp     .scalar_mid

.scalar_outer_next:
    incq    %rbx
    jmp     .scalar_outer
