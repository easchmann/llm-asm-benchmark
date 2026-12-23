    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # rbx = n * 8 (stride in bytes)
    movq    %r13, %rbx
    shlq    $3, %rbx

    # rbp = n - 1
    movq    %r13, %rbp
    decq    %rbp

    # Load 0.2 constant into xmm5
    movsd   .LC0(%rip), %xmm5

.Ltloop:
    testq   %r12, %r12
    jle     .Lend

    # ---- Pass 1: B from A ----
    movq    $1, %r8          # i = 1
.Lp1_outer:
    cmpq    %rbp, %r8
    jge     .Lp1_outer_done

    # Compute row pointers
    movq    %r8, %r9
    imulq   %rbx, %r9        # r9 = i*n*8
    movq    %r9, %r10
    addq    %r14, %r10       # r10 = A + i*n*8 (center)
    movq    %r10, %r11
    subq    %rbx, %r11       # r11 = A + (i-1)*n*8 (up)
    movq    %r10, %rdx
    addq    %rbx, %rdx       # rdx = A + (i+1)*n*8 (down)
    movq    %r9, %rcx
    addq    %r15, %rcx       # rcx = B + i*n*8 (B row)

    # Inner j loop
    movq    $1, %r9          # j = 1
.Lp1_inner:
    cmpq    %rbp, %r9
    jge     .Lp1_inner_done

    movsd   (%r10,%r9,8), %xmm0
    addsd   -8(%r10,%r9,8), %xmm0
    addsd   8(%r10,%r9,8), %xmm0
    addsd   (%r11,%r9,8), %xmm0
    addsd   (%rdx,%r9,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)

    incq    %r9
    jmp     .Lp1_inner

.Lp1_inner_done:
    incq    %r8
    jmp     .Lp1_outer
.Lp1_outer_done:

    # ---- Pass 2: A from B ----
    movq    $1, %r8          # i = 1
.Lp2_outer:
    cmpq    %rbp, %r8
    jge     .Lp2_outer_done

    # Compute row pointers for B
    movq    %r8, %r9
    imulq   %rbx, %r9        # r9 = i*n*8
    movq    %r9, %r10
    addq    %r15, %r10       # r10 = B + i*n*8 (center B)
    movq    %r10, %r11
    subq    %rbx, %r11       # r11 = B + (i-1)*n*8 (up B)
    movq    %r10, %rdx
    addq    %rbx, %rdx       # rdx = B + (i+1)*n*8 (down B)

    # Row pointer for A
    movq    %r9, %rcx
    addq    %r14, %rcx       # rcx = A + i*n*8 (A row)

    # Inner j loop
    movq    $1, %r9          # j = 1
.Lp2_inner:
    cmpq    %rbp, %r9
    jge     .Lp2_inner_done

    movsd   (%r10,%r9,8), %xmm0
    addsd   -8(%r10,%r9,8), %xmm0
    addsd   8(%r10,%r9,8), %xmm0
    addsd   (%r11,%r9,8), %xmm0
    addsd   (%rdx,%r9,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)

    incq    %r9
    jmp     .Lp2_inner

.Lp2_inner_done:
    incq    %r8
    jmp     .Lp2_outer
.Lp2_outer_done:

    decq    %r12
    jmp     .Ltloop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
