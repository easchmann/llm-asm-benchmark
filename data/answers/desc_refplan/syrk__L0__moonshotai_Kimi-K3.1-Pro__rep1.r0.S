    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx

    # rbx = largest multiple of 4 not exceeding m.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r9          # Current row of C.
    movq    %rcx, %r8          # Row i of A.
    xorl    %edx, %edx         # i = 0.

.Lsyrk_row_loop:
    movq    %rcx, %r10         # Row j of A, initially row 0.
    xorl    %r11d, %r11d       # j = 0.

.Lsyrk_j_loop:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax         # k = 0.

.Lsyrk_vector_loop:
    cmpq    %rbx, %rax
    jae     .Lsyrk_vector_done

    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lsyrk_vector_loop

.Lsyrk_vector_done:
    # Reduce the four accumulator lanes to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lsyrk_scalar_loop:
    cmpq    %rsi, %rax
    jae     .Lsyrk_dot_done

    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lsyrk_scalar_loop

.Lsyrk_dot_done:
    # C[i][j] = beta * C[i][j] + alpha * dot.
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lsyrk_j_loop

    leaq    (%r9,%rdi,8), %r9
    leaq    (%r8,%rsi,8), %r8
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lsyrk_row_loop

    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
