    .text
    .globl heat3d
    .type heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rbx = number of interior points in each dimension, n - 2.
    leaq    -2(%rsi), %rbx

    # r13 = n * 8, the byte distance between adjacent j rows.
    leaq    0(,%rsi,8), %r13

    # r12 = n^2 * 8, the byte distance between adjacent i planes.
    movq    %rsi, %rax
    imulq   %rsi, %rax
    movq    %rax, %r12
    salq    $3, %r12

    # Negative strides for the opposite neighbors.
    movq    %r12, %r14
    negq    %r14
    movq    %r13, %r15
    negq    %r15

    # r8/r9 always hold the source/destination arrays for a sweep.
    movq    %rdx, %r8
    movq    %rcx, %r9

    vbroadcastsd .LC_eighth(%rip), %ymm14
    vbroadcastsd .LC_two(%rip), %ymm15

    # Each outer iteration performs A -> B followed by B -> A.
.Lstep_loop:
    movl    $2, %edx

.Lsweep_loop:
    # Start both pointers at element (1,1,1).
    leaq    8(%r8,%r12), %r10
    addq    %r13, %r10
    leaq    8(%r9,%r12), %r11
    addq    %r13, %r11

    movq    %rbx, %rbp              # i iterations

.Li_loop:
    movq    %rbx, %rcx              # j iterations

.Lj_loop:
    movq    %rbx, %rax              # remaining k elements in this row

.Lk_vector_test:
    cmpq    $4, %rax
    jb      .Lk_tail

    # ymm0 = center, ymm1 = 2 * center, ymm2 = stencil accumulator.
    vmovupd (%r10), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm1

    # The accumulation follows:
    # ((Di + Dj-contribution) + Dk-contribution), with each Dj/Dk
    # center subtraction performed explicitly.
    vmovupd (%r10,%r12), %ymm2       # A(i+1,j,k)
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10,%r14), %ymm2, %ymm2 # A(i-1,j,k)

    vaddpd  (%r10,%r13), %ymm2, %ymm2 # A(i,j+1,k)
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10,%r15), %ymm2, %ymm2 # A(i,j-1,k)

    vaddpd  8(%r10), %ymm2, %ymm2     # A(i,j,k+1)
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%r10), %ymm2, %ymm2    # A(i,j,k-1)

    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lk_vector_test

.Lk_tail:
    testq   %rax, %rax
    jz      .Lrow_done

.Lk_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1

    vmovsd  (%r10,%r12), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%r14), %xmm2, %xmm2

    vaddsd  (%r10,%r13), %xmm2, %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%r15), %xmm2, %xmm2

    vaddsd  8(%r10), %xmm2, %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%r10), %xmm2, %xmm2

    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lk_scalar_loop

.Lrow_done:
    # After n-2 outputs the pointers are at k=n-1.  Advancing two
    # elements positions them at k=1 of the next j row.
    addq    $16, %r10
    addq    $16, %r11
    decq    %rcx
    jnz     .Lj_loop

    # Move from the row following the last interior j row to (i+1,1,1).
    addq    %r13, %r10
    addq    %r13, %r10
    addq    %r13, %r11
    addq    %r13, %r11
    decq    %rbp
    jnz     .Li_loop

    # Swap source and destination for the other half of this step.
    xchgq   %r8, %r9
    decq    %rdx
    jnz     .Lsweep_loop

    decq    %rdi
    jnz     .Lstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .p2align 3
.LC_eighth:
    .double 0.125
.LC_two:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
