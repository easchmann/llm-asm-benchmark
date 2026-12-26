    .text
    .globl syrk
    .type syrk, @function
syrk:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta
    pushq   %rbx

    # rbx = largest multiple of 4 not exceeding m
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r9           # r9  = current row of C
    movq    %rcx, %r8           # r8  = row i of A
    xorl    %edx, %edx          # rdx = i = 0

.Louter_loop:
    movq    %rcx, %r10          # r10 = row j of A, initially row 0
    xorl    %r11d, %r11d        # r11 = j = 0

.Linner_loop:
    vxorpd  %ymm2, %ymm2, %ymm2 # four-lane dot-product accumulator
    xorl    %eax, %eax          # rax = k = 0

.Lvector_loop:
    cmpq    %rbx, %rax
    jae     .Lreduce

    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four lanes of ymm2 to a scalar in the low half of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lscalar_tail:
    cmpq    %rsi, %rax
    jae     .Ldot_done

    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lscalar_tail

.Ldot_done:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10 # advance to row j+1 of A
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Linner_loop         # continue while j <= i

    leaq    (%r9,%rdi,8), %r9   # next row of C
    leaq    (%r8,%rsi,8), %r8   # next row i of A
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Louter_loop

    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
