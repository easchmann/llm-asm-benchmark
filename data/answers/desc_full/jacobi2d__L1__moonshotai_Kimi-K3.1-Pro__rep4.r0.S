    .section .rodata
    .p2align 3
.Ljacobi2d_constant:
    .double 0.2

    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rbx = remaining time steps
    # rbp = n - 2, the number of interior rows/columns
    # r12 = row stride in bytes
    # r13 = negative row stride in bytes
    movq    %rdi, %rbx
    leaq    -2(%rsi), %rbp
    movq    %rsi, %r12
    shlq    $3, %r12
    movq    %r12, %r13
    negq    %r13

    vbroadcastsd .Ljacobi2d_constant(%rip), %ymm2

.Ltime_loop:
    # The two phases are A -> B and B -> A.
    movq    %rdx, %r14             # source base
    movq    %rcx, %r15             # destination base
    movl    $2, %eax

.Lphase_loop:
    # Start at element (1,1).
    leaq    8(%r14,%r12), %r8      # current source element
    leaq    8(%r15,%r12), %r9      # current destination element
    movq    %rbp, %r10             # interior rows remaining

.Lrow_loop:
    movq    %rbp, %r11             # interior columns remaining

.Lvector_test:
    cmpq    $4, %r11
    jb      .Lscalar_test

    # Compute four adjacent points.  Unaligned loads/stores are used
    # because neither row starts nor individual matrix elements are
    # guaranteed to have 32-byte alignment.
    vmovupd (%r8), %ymm0           # center
    vmovupd -8(%r8), %ymm1         # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8), %ymm1          # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r8,%r12), %ymm1      # below
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r8,%r13), %ymm1      # above
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r11
    jmp     .Lvector_test

.Lscalar_test:
    testq   %r11, %r11
    je      .Lrow_done

.Lscalar_loop:
    vmovsd  (%r8), %xmm0
    vaddsd  -8(%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  (%r8,%r12), %xmm0, %xmm0
    vaddsd  (%r8,%r13), %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jne     .Lscalar_loop

.Lrow_done:
    # Both pointers have advanced by (n-2)*8 bytes.  Adding 16 bytes
    # moves them to column 1 of the next row.
    addq    $16, %r8
    addq    $16, %r9
    decq    %r10
    jne     .Lrow_loop

    # Swap source and destination for the second phase.
    xchgq   %r14, %r15
    decl    %eax
    jne     .Lphase_loop

    decq    %rbx
    jne     .Ltime_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
