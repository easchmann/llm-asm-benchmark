    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve loop dimensions and set up row bases and byte strides.
    movq    %rdi, %rbx              # rows remaining = ni
    movq    %rdx, %rbp              # nk
    leaq    (,%rdx,8), %rdi         # A row stride = nk * 8
    leaq    (,%rsi,8), %r15         # B/C row stride = nj * 8
    movq    %rcx, %r12              # current C row
    movq    %r8, %r13               # current A row
    movq    %r9, %r14               # original B base

    vbroadcastsd %xmm0, %ymm6       # alpha in all lanes
    vbroadcastsd %xmm1, %ymm7       # beta in all lanes

.Lrow_loop:
    movq    %rsi, %rax              # columns remaining = nj
    xorl    %ecx, %ecx              # current column byte offset

.Lcolumn_loop:
    cmpq    $4, %rax
    jb      .Lscalar_columns

    # Four-column vector block.
    leaq    (%r12,%rcx), %r11       # &C[i,j]
    movq    %r13, %r8               # &A[i,0]
    leaq    (%r14,%rcx), %r9        # &B[0,j]
    movq    %rbp, %r10              # k countdown

    vmovupd (%r11), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0     # beta * C[i,j:j+3]

.Lvector_k_loop:
    vbroadcastsd (%r8), %ymm2       # A[i,k]
    vmulpd  %ymm6, %ymm2, %ymm2     # alpha * A[i,k]
    vmovupd (%r9), %ymm1            # B[k,j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $8, %r8
    addq    %r15, %r9
    decq    %r10
    jne     .Lvector_k_loop

    vmovupd %ymm0, (%r11)
    addq    $32, %rcx
    subq    $4, %rax
    jmp     .Lcolumn_loop

.Lscalar_columns:
    testq   %rax, %rax
    je      .Lrow_done

.Lscalar_loop:
    leaq    (%r12,%rcx), %r11       # &C[i,j]
    movq    %r13, %r8               # &A[i,0]
    leaq    (%r14,%rcx), %r9        # &B[0,j]
    movq    %rbp, %r10              # k countdown

    vmovsd  (%r11), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0     # beta * C[i,j]

.Lscalar_k_loop:
    vmovsd  (%r8), %xmm2            # A[i,k]
    vmulsd  %xmm6, %xmm2, %xmm2     # alpha * A[i,k]
    vmovsd  (%r9), %xmm1            # B[k,j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r8
    addq    %r15, %r9
    decq    %r10
    jne     .Lscalar_k_loop

    vmovsd  %xmm0, (%r11)
    addq    $8, %rcx
    decq    %rax
    jne     .Lscalar_loop

.Lrow_done:
    addq    %r15, %r12              # next C row
    addq    %rdi, %r13              # next A row
    decq    %rbx
    jne     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
