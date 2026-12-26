.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq    $1, %rdi                # rdi = 2 * tsteps (half-steps)

    # Broadcast 0.2 to all lanes of ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # Compute vector loop end: 1 + ((n-2) & -4) -> r13 (constant)
    movq    %rsi, %r13
    subq    $2, %r13
    andq    $-4, %r13
    addq    $1, %r13

.half_step_loop:
    # n-1 in rax for scalar loop limit (recomputed each half-step)
    leaq    -1(%rsi), %rax

    # Row pointers for i = 1
    leaq    (%rdx,%rsi,8), %r10     # src row 1
    movq    %rdx, %rbx              # src row 0
    leaq    (%r10,%rsi,8), %r12     # src row 2 = row1 + n*8
    leaq    (%rcx,%rsi,8), %r11     # dst row 1

    movq    $1, %r8                 # row index i = 1

.row_loop:
    movq    $1, %r9                 # column index j = 1

.vector_loop:
    cmpq    %r13, %r9
    jge     .scalar_loop

    # centre
    vmovupd (%r10,%r9,8), %ymm0
    # left
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # right
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # down (i+1)
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # up (i-1)
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0
    # store
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .vector_loop

.scalar_loop:
    cmpq    %rax, %r9               # j < n-1 ?
    jge     .row_done

    movsd   (%r10,%r9,8), %xmm0     # centre
    addsd   -8(%r10,%r9,8), %xmm0   # left
    addsd   8(%r10,%r9,8), %xmm0    # right
    addsd   (%r12,%r9,8), %xmm0     # down
    addsd   (%rbx,%r9,8), %xmm0     # up
    mulsd   %xmm15, %xmm0           # * 0.2
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .scalar_loop

.row_done:
    # Advance all row pointers by one row (8*n bytes)
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    incq    %r8
    cmpq    %rax, %r8               # i < n-1 ?
    jl      .row_loop

    # Swap source and destination base pointers
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .half_step_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.section .rodata
.align 8
.LC0:
    .double 0.2
