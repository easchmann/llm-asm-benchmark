.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Broadcast 0.2 to ymm15
    vbroadcastsd  const_0_2(%rip), %ymm15

    # r13 = row_stride = 8 * n
    movq    %rsi, %r13
    shlq    $3, %r13

    # r14 = vector_limit = 1 + ((n-2) & -4)
    movq    %rsi, %r14
    subq    $2, %r14
    andq    $-4, %r14
    addq    $1, %r14

    # rax = n_minus_1 = n - 1
    leaq    -1(%rsi), %rax

    # rdi = 2 * tsteps (half-steps)
    shlq    $1, %rdi

.Lhalf_step_loop:
    # Set row pointers for i = 1
    movq    %rdx, %r10            # source row i (row 1)
    addq    %r13, %r10
    movq    %rdx, %rbx            # source row i-1 (row 0)
    movq    %rdx, %r12            # source row i+1 (row 2)
    addq    %r13, %r12
    addq    %r13, %r12
    movq    %rcx, %r11            # destination row i (row 1)
    addq    %r13, %r11

    # Row loop: i from 1 to n-2 (i < n-1)
    movq    $1, %r8               # i = 1
.Lrow_loop:
    # Vector loop: j from 1 while j < vector_limit, step 4
    movq    $1, %r9               # j = 1
.Lvector_loop:
    cmpq    %r14, %r9
    jge     .Lvector_done

    # Load centre (row i, columns j..j+3)
    vmovupd (%r10,%r9,8), %ymm0
    # Load left (columns j-1..j+2)
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Load right (columns j+1..j+4)
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Load up (row i+1, columns j..j+3)
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Load down (row i-1, columns j..j+3)
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0
    # Store to destination (row i, columns j..j+3)
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvector_loop
.Lvector_done:

    # Scalar loop: j from vector_limit while j < n-1
    movq    %r14, %r9             # j = vector_limit
.Lscalar_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_done

    # Scalar computation for column j
    movsd   (%r10,%r9,8), %xmm0       # centre
    movsd   -8(%r10,%r9,8), %xmm1     # left
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r9,8), %xmm1      # right
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r9,8), %xmm1       # up
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%r9,8), %xmm1       # down
    addsd   %xmm1, %xmm0
    mulsd   const_0_2(%rip), %xmm0    # multiply by 0.2
    movsd   %xmm0, (%r11,%r9,8)       # store

    incq    %r9
    jmp     .Lscalar_loop
.Lscalar_done:

    # Advance to next row
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    cmpq    %rax, %r8           # i < n-1 ?
    jl      .Lrow_loop

    # Swap source and destination for next half-step
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .Lhalf_step_loop

    # Epilogue
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
