    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the arguments in persistent registers.
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # m
    movq    %rdx, %r14              # C
    movq    %rcx, %r15              # A

    # Precompute row strides in bytes.
    leaq    (,%r12,8), %rdi         # 8*n
    leaq    (,%r13,8), %rsi         # 8*m

    movq    %r14, %r8               # pointer to C row i
    movq    %r15, %r9               # pointer to A row i
    xorl    %ebx, %ebx              # i = 0

    vbroadcastsd %xmm1, %ymm2       # four copies of beta

.Lrow_loop:
    # Scale C[i,0] through C[i,i].
    leaq    1(%rbx), %rax           # number of lower-triangle entries
    movq    %r8, %r10

.Lscale_vector_test:
    cmpq    $4, %rax
    jb      .Lscale_tail_test

    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)

    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lscale_vector_test

.Lscale_tail_test:
    testq   %rax, %rax
    jz      .Lupdates_begin

.Lscale_tail_loop:
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)

    addq    $8, %r10
    decq    %rax
    jnz     .Lscale_tail_loop

.Lupdates_begin:
    xorl    %ecx, %ecx              # k = 0

.Lk_loop:
    # t = alpha * A[i,k]
    vmovsd  (%r9,%rcx,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4

    movq    %r8, %r10               # &C[i,0]
    leaq    (%r15,%rcx,8), %r11     # &A[0,k]
    leaq    1(%rbx), %rdx           # j count = i+1

.Lj_loop:
    vmovsd  (%r11), %xmm5           # A[j,k]
    vmulsd  %xmm4, %xmm5, %xmm5     # t * A[j,k]

    vmovsd  (%r10), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10)

    addq    $8, %r10                # next C[i,j]
    addq    %rsi, %r11              # next A[j,k]
    decq    %rdx
    jnz     .Lj_loop

    incq    %rcx
    cmpq    %r13, %rcx
    jb      .Lk_loop

    addq    %rdi, %r8               # next C row
    addq    %rsi, %r9               # next A row
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
