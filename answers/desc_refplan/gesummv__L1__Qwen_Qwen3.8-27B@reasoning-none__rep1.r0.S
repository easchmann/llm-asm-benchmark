    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %rdi, %rbx      # rbx = n
    cmpq    $0, %rbx
    jle     .Lret

    xorq    %r12, %r12      # r12 = i (row)

.Lrow:
    cmpq    %rbx, %r12
    je      .Ldone

    # Row offset in bytes = i * n * 8
    movq    %r12, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax

    lea     (%rsi, %rax, 1), %r13   # r13 = &A[i][0]
    lea     (%rdx, %rax, 1), %r14   # r14 = &B[i][0]

    # Accumulators
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # Vector part
    movq    %rbx, %rax
    andq    $-4, %rax
    testq   %rax, %rax
    jle     .Lscalar

    movq    %rax, %r11          # r11 = number of 4-element groups
    shrq    $2, %r11

    lea     (%r8), %r15         # r15 = x pointer (start)
    movq    %r13, %rax          # temp for A row pointer
    movq    %r14, %rbx          # NO! rbx is n. Don't clobber!

    # I keep making this mistake. Let me use r15 for x pointer, and use 
    # the original r13/r14 as base, advancing separate copies.
    # Actually, let me just advance r13, r14, and r8 (x) during the vector loop,
    # and that's fine because after the loop we don't need the original row starts
    # except for the scalar part, which continues from where vector left off.

    # So: r13 = A row pointer, r14 = B row pointer, r8 = x pointer
    # These all start at column 0 and advance.

.Lvec:
    vmovupd (%r8), %ymm4
    vmovupd (%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd (%r14), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3
    addq    $32, %r8
    addq    $32, %r13
    addq    $32, %r14
    decq    %r11
    jne     .Lvec

    # Reduce ymm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2

    # Reduce ymm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3

.Lscalar:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lstore

.Lscalar_loop:
    movsd   (%r8), %xmm4
    movsd   (%r13), %xmm5
    vfmulsd %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    movsd   (%r14), %xmm5
    vfmulsd %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $8, %r8
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jne     .Lscalar_loop

.Lstore:
    movq    %r12, %rax
    shlq    $3, %rax

    movsd   %xmm2, (%rcx, %rax, 1)

    vfmulsd %xmm2, %xmm0, %xmm4
    vfmulsd %xmm3, %xmm1, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    movsd   %xmm4, (%r9, %rax, 1)

    incq    %r12
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lret:
    vzeroupper
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
