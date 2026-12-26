    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx

    # rbx = m rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r9           # r9 = current row of C
    xorl    %edx, %edx          # rdx = i
    movq    %rcx, %r8           # r8 = row i of A

.Lrow_loop:
    movq    %rcx, %r10          # r10 = row j of A, initially row 0
    xorl    %r11d, %r11d        # r11 = j

.Lcol_loop:
    vxorpd  %ymm2, %ymm2, %ymm2 # four-lane dot-product accumulator
    xorl    %eax, %eax          # rax = k

.Lvector_loop:
    cmpq    %rbx, %rax
    jae     .Lreduce_dot

    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce_dot:
    # Sum the high and low 128-bit halves, then the two remaining lanes.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rsi, %rax
    jae     .Lstore

    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lscalar_loop

.Lstore:
    # C[i][j] = beta * C[i][j] + alpha * dot(A[i], A[j]).
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10 # advance A row-j pointer by 8*m
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcol_loop          # continue while j <= i

    leaq    (%r9,%rdi,8), %r9   # advance C row pointer by 8*n
    leaq    (%r8,%rsi,8), %r8   # advance A row-i pointer by 8*m
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
