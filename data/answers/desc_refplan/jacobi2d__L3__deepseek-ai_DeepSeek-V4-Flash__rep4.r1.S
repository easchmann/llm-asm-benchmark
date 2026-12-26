    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    addq    %rdi, %rdi                  # rdi = 2*tsteps (half-steps)
    movq    %rsi, %r13                  # r13 = n
    shlq    $3, %r13                    # r13 = 8*n (byte stride per row)

    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Setup pointers for row i=1
    movq    %rdx, %rbx                  # rbx = src_prev = row0 (A or B)
    leaq    (%rdx,%r13), %r10           # r10 = src_cur = row1
    leaq    (%r10,%r13), %r12           # r12 = src_next = row2
    leaq    (%rcx,%r13), %r11           # r11 = dst_cur = row1 (B or A)

    movq    $1, %r8                     # i = 1
    leaq    -1(%rsi), %rax              # rax = n-1 (row loop upper bound, exclusive)

.Lrow_loop:
    cmpq    %rax, %r8
    jge     .Lrow_done

    # Compute vector end: end = 1 + ((n-2) & ~3)
    leaq    -2(%rsi), %r14
    andq    $-4, %r14
    addq    $1, %r14                    # r14 = vector_end

    movq    $1, %r9                     # j = 1

.Lvec_loop:
    cmpq    %r14, %r9
    jge     .Lscalar_loop

    vmovupd (%r10,%r9,8), %ymm0
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    leaq    -1(%rsi), %r14              # r14 = n-1
    cmpq    %r14, %r9
    jge     .Lrow_continue

    movsd   (%r10,%r9,8), %xmm0
    addsd   -8(%r10,%r9,8), %xmm0
    addsd   8(%r10,%r9,8), %xmm0
    addsd   (%rbx,%r9,8), %xmm0
    addsd   (%r12,%r9,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_continue:
    # Advance pointers by 8*n
    addq    %r13, %rbx
    addq    %r13, %r10
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    # Swap source/dest
    movq    %rdx, %r14
    movq    %rcx, %rdx
    movq    %r14, %rcx

    decq    %rdi
    jmp     .Lhalf_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
