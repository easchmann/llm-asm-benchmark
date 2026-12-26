.section .rodata
.align 32
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Broadcast 0.2 to ymm15
    vbroadcastsd const_0_2(%rip), %ymm15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Total half-steps = 2 * tsteps
    shlq    $1, %rdi

    # Compute row stride = n * 8 in r14
    movq    %rsi, %r14
    shlq    $3, %r14        # r14 = n * 8

    # Compute vector loop end: 1 + ((n-2) & -4)  -> store in r13
    movq    %rsi, %r13
    subq    $2, %r13
    andq    $-4, %r13
    addq    $1, %r13

half_step_loop:
    # Set up row pointers for first interior row (i = 1)
    # r10 = src row 1, rbx = src row 0, r12 = src row 2, r11 = dst row 1
    leaq    (%rdx, %r14), %r10      # rdx + row_stride
    movq    %rdx, %rbx               # rdx + 0
    leaq    (%rdx, %r14, 2), %r12    # rdx + 2*row_stride
    leaq    (%rcx, %r14), %r11      # rcx + row_stride

    # Row index i = 1
    movq    $1, %r8

row_loop:
    # Column index j = 1
    movq    $1, %r9

vector_col_loop:
    # Vector part: process 4 columns at a time while j < vector_end (r13)
    cmpq    %r13, %r9
    jge     scalar_col_loop

    # Load center, left, right, down, up
    vmovupd (%r10,%r9,8), %ymm0          # center
    vmovupd -8(%r10,%r9,8), %ymm1        # left
    vmovupd 8(%r10,%r9,8), %ymm2         # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1          # down (i+1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1          # up (i-1)
    vaddpd  %ymm1, %ymm0, %ymm0

    # Multiply by 0.2 and store
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     vector_col_loop

scalar_col_loop:
    # Scalar part: process remaining columns while j < n-1
    # Compute n-1 in rax
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     row_advance

    # Scalar computation using xmm registers
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     scalar_col_loop

row_advance:
    # Advance all row pointers by one row (row_stride bytes)
    addq    %r14, %r10
    addq    %r14, %rbx
    addq    %r14, %r12
    addq    %r14, %r11

    incq    %r8
    # Continue row loop while i < n-1
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jl      row_loop

    # Swap source and destination for next half-step
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     half_step_loop

    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    vzeroupper
    ret
