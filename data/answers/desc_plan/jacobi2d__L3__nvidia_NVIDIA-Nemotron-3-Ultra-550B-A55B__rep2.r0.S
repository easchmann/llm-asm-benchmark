.section .rodata
.align 8
.LC0_2:
    .quad 0x3fc999999999999a   # 0.2 as double

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # R12 = tsteps
    movq    %rsi, %r14          # R14 = n
    movq    %rdx, %r15          # R15 = A
    movq    %rcx, %rbx          # RBX = B

    # Compute row_stride = n * 8 (bytes)
    movq    %r14, %r13
    salq    $3, %r13            # R13 = row_stride

    # Compute interior_cols = n - 2, vec_iters = interior_cols / 4, rem = interior_cols % 4
    movq    %r14, %rax
    subq    $2, %rax            # RAX = interior_cols
    xorq    %rdx, %rdx
    movq    $4, %r10            # divisor (caller-saved, okay to use)
    divq    %r10                # RAX = quotient, RDX = remainder
    movq    %rax, %r8           # R8 = vec_iters
    movq    %rdx, %r9           # R9 = rem

    # Load constant 0.2 and broadcast to YMM0
    vmovsd  .LC0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0   # YMM0 = {0.2, 0.2, 0.2, 0.2}

.Louter:                        # Outer loop over tsteps
    # ========== First pass: A -> B ==========
    # Set up base pointers for first row (interior row 1)
    movq    %r15, %r10          # base_up    = A
    movq    %r15, %r11          # base_curr  = A
    addq    %r13, %r11          #            + row_stride
    movq    %r15, %rax          # base_down  = A
    addq    %r13, %rax
    addq    %r13, %rax          #            + 2*row_stride
    movq    %rbx, %rcx          # base_dest  = B
    addq    %r13, %rcx          #            + row_stride

    # Row counter = n - 2
    movq    %r14, %rbp
    subq    $2, %rbp            # RBP = n-2

.Lrow1:                         # Loop over interior rows
    movq    $8, %rdx            # col_off = 8 (column 1)

    # Vector loop (4 doubles per iteration)
    movq    %r8, %rsi           # RSI = vec_iters
    testq   %rsi, %rsi
    jz      .Lscalar1

.Lvec1:
    vmovupd (%r11,%rdx), %ymm1          # center
    vmovupd -8(%r11,%rdx), %ymm2        # left
    vmovupd 8(%r11,%rdx), %ymm3         # right
    vmovupd (%r10,%rdx), %ymm4          # up
    vmovupd (%rax,%rdx), %ymm5          # down

    vaddpd  %ymm2, %ymm1, %ymm1         # center + left
    vaddpd  %ymm3, %ymm1, %ymm1         # + right
    vaddpd  %ymm4, %ymm1, %ymm1         # + up
    vaddpd  %ymm5, %ymm1, %ymm1         # + down
    vmulpd  %ymm0, %ymm1, %ymm1         # * 0.2
    vmovupd %ymm1, (%rcx,%rdx)          # store to B

    addq    $32, %rdx                   # col_off += 32
    decq    %rsi
    jnz     .Lvec1

    # Scalar remainder loop
.Lscalar1:
    movq    %r9, %rdi           # RDI = rem
    testq   %rdi, %rdi
    jz      .Lrow1_advance

.Lscalar1_loop:
    vmovsd  (%r11,%rdx), %xmm1          # center
    vmovsd  -8(%r11,%rdx), %xmm2        # left
    vmovsd  8(%r11,%rdx), %xmm3         # right
    vmovsd  (%r10,%rdx), %xmm4          # up
    vmovsd  (%rax,%rdx), %xmm5          # down

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1         # * 0.2 (low 64 bits of XMM0)
    vmovsd  %xmm1, (%rcx,%rdx)          # store to B

    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar1_loop

.Lrow1_advance:
    # Advance base pointers to next row
    addq    %r13, %r10
    addq    %r13, %r11
    addq    %r13, %rax
    addq    %r13, %rcx

    decq    %rbp
    jnz     .Lrow1

    # ========== Second pass: B -> A ==========
    movq    %rbx, %r10          # base_up    = B
    movq    %rbx, %r11          # base_curr  = B
    addq    %r13, %r11
    movq    %rbx, %rax          # base_down  = B
    addq    %r13, %rax
    addq    %r13, %rax
    movq    %r15, %rcx          # base_dest  = A
    addq    %r13, %rcx

    movq    %r14, %rbp
    subq    $2, %rbp            # RBP = n-2

.Lrow2:
    movq    $8, %rdx

    movq    %r8, %rsi
    testq   %rsi, %rsi
    jz      .Lscalar2

.Lvec2:
    vmovupd (%r11,%rdx), %ymm1
    vmovupd -8(%r11,%rdx), %ymm2
    vmovupd 8(%r11,%rdx), %ymm3
    vmovupd (%r10,%rdx), %ymm4
    vmovupd (%rax,%rdx), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rdx)

    addq    $32, %rdx
    decq    %rsi
    jnz     .Lvec2

.Lscalar2:
    movq    %r9, %rdi
    testq   %rdi, %rdi
    jz      .Lrow2_advance

.Lscalar2_loop:
    vmovsd  (%r11,%rdx), %xmm1
    vmovsd  -8(%r11,%rdx), %xmm2
    vmovsd  8(%r11,%rdx), %xmm3
    vmovsd  (%r10,%rdx), %xmm4
    vmovsd  (%rax,%rdx), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rdx)

    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar2_loop

.Lrow2_advance:
    addq    %r13, %r10
    addq    %r13, %r11
    addq    %r13, %rax
    addq    %r13, %rcx

    decq    %rbp
    jnz     .Lrow2

    # Decrement tsteps and loop
    decq    %r12
    jnz     .Louter

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
