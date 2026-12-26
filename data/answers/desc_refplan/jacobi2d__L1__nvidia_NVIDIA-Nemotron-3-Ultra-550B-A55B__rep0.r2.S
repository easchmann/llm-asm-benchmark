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
    # Half-step counter = 2 * tsteps
    shlq    $1, %rdi

    # Row stride in bytes = 8 * n (constant for all half-steps)
    movq    %rsi, %r13
    shlq    $3, %r13            # %r13 = 8*n

    # Vector loop limit: 1 + ((n-2) & -4)  (exclusive upper bound for j)
    movq    %rsi, %r14
    subq    $2, %r14            # n-2
    andq    $-4, %r14           # round down to multiple of 4
    addq    $1, %r14            # %r14 = vector_limit

half_step_loop:
    # src = %rdx, dst = %rcx
    # Set up pointers for first interior row (i = 1)
    movq    %rdx, %r10          # src row i
    addq    %r13, %r10          # r10 = src + 8*n   (row 1)
    movq    %rdx, %rbx          # rbx = src row i-1 (row 0)
    movq    %rdx, %r12
    addq    %r13, %r12          # r12 = src + 8*n   (row 1)
    addq    %r13, %r12          # r12 = src + 16*n  (row 2)
    movq    %rcx, %r11
    addq    %r13, %r11          # r11 = dst + 8*n   (row 1)

    # Row index i in %r8, from 1 to n-2 inclusive
    movq    $1, %r8

row_loop:
    # Vectorized part: j from 1 to vector_limit-1, step 4
    movq    $1, %r9             # j = 1
    jmp     vec_loop_check

vec_loop:
    # Load center, left, right, above, below
    vmovupd (%r10,%r9,8), %ymm0          # center
    vmovupd -8(%r10,%r9,8), %ymm1        # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1         # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1          # above
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1          # below
    vaddpd  %ymm1, %ymm0, %ymm0
    # Multiply by 0.2 and store
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9

vec_loop_check:
    cmpq    %r14, %r9
    jl      vec_loop

    # Scalar part: j from current %r9 to n-2 inclusive
    # Compute scalar bound = n-1 (exclusive)
    movq    %rsi, %rax
    decq    %rax                # %rax = n-1

scalar_loop_check:
    cmpq    %rax, %r9
    jge     scalar_loop_end

    movsd   (%r10,%r9,8), %xmm0          # center
    addsd   -8(%r10,%r9,8), %xmm0        # left
    addsd   8(%r10,%r9,8), %xmm0         # right
    addsd   (%rbx,%r9,8), %xmm0          # above
    addsd   (%r12,%r9,8), %xmm0          # below
    mulsd   const_0_2(%rip), %xmm0       # *0.2
    movsd   %xmm0, (%r11,%r9,8)          # store

    incq    %r9
    jmp     scalar_loop_check

scalar_loop_end:
    # Advance row pointers by one row (8*n bytes)
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11

    incq    %r8
    # After scalar loop, %r9 == n-1 (exclusive bound). Use it for row loop condition.
    cmpq    %r9, %r8
    jl      row_loop

    # Swap source and destination for next half-step
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %rdi
    jnz     half_step_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
