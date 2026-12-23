    .file   "heat3d.S"
    .globl  heat3d
    .type   heat3d, @function
    .text

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r12
    movq    %rcx, %r13

    cmpq    $0, %r15
    jle     .Lret
    cmpq    $3, %r14
    jl      .Lret

    movq    %r12, %r11
    movq    %r13, %rbx

    movq    %r14, %r13
    imulq   %r13, %r13
    salq    $3, %r13          # r13 = n^2 * 8
    movq    %r14, %r12
    salq    $3, %r12          # r12 = n * 8

    movsd   .Lc125, %xmm1

    movq    $1, %r8           # i
.Li_loop:
    movq    $1, %r9           # j
.Lj_loop:
    movq    $1, %r10          # k
.Lk_loop:
    /* idx = (i*n + j)*n + k */
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r9,  %rax
    imulq   %r14, %rax
    addq    %r10, %rax

    /* src_addr = r11 + 8*idx */
    movq    %rax, %rcx
    leaq    (%r11, %rcx, 8), %rcx

    /* dst_addr = rbx + 8*idx */
    leaq    (%rbx, %rcx, 8), %rdx

    /* Load center */
    movsd   (%rcx), %xmm2

    /* D_i: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] */
    leaq    (%rcx, %r13), %rax
    movsd   (%rax), %xmm3
    subq    %r13, %rax
    movsd   (%rax), %xmm4
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm3, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    /* D_j: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k] */
    leaq    (%rcx, %r12), %rax
    movsd   (%rax), %xmm3
    subq    %r12, %rax
    movsd   (%rax), %xmm4
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm3, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6

    /* D_k: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1] */
    leaq    (%rcx, $8), %rax
    movsd   (%rax), %xmm3
    subq    $8, %rax
    movsd   (%rax), %xmm4
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm3, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6

    /* B = A + 0.125 * (Di + Dj + Dk) */
    mulsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm6, (%rdx)

    /* Next k */
    addq    $1, %r10
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %r10
    jle     .Lk_loop

    /* Next j */
    addq    $1, %r9
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %r9
    jle     .Lj_loop

    /* Next i */
    addq    $1, %r8
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %r8
    jle     .Li_loop

    /* Swap src and dst */
    movq    %r11, %rax
    movq    %rbx, %r11
    movq    %rax, %rbx

    /* Decrement tsteps */
    decq    %r15
    cmpq    $0, %r15
    jg      .Li_loop

.Lret:
    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size   heat3d, .-heat3d

    .align 8
.Lc125:
    .quad   4591645608960000000

    .section .note.GNU-stack,"",@progbits
