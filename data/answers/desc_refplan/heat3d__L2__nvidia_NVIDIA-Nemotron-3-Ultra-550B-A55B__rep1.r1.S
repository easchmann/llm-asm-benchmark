.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for n-2, n-1, centre_i1, vector_end_k (40 bytes for 16-byte alignment)
    subq    $40, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # half_steps = 2 * tsteps
    shlq    $1, %rdi

    # r11 = n8 = n * 8
    leaq    (,%rsi,8), %r11

    # r15 = plane_size = 8 * n * n
    movq    %rsi, %rax
    imulq   %rsi, %rax          # n*n
    shlq    $3, %rax            # 8*n*n
    movq    %rax, %r15

    # n_minus_2 = n - 2
    leaq    -2(%rsi), %rax
    movq    %rax, 0(%rsp)

    # n_minus_1 = n - 1
    leaq    -1(%rsi), %rax
    movq    %rax, 8(%rsp)

    # vector_end_k = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax            # n-2
    andq    $-4, %rax           # (n-2) & -4
    addq    $1, %rax            # +1
    movq    %rax, 24(%rsp)

    # Load 0.125 into ymm15 (broadcast)
    vmovaps const_0_125(%rip), %ymm15

.half_step_loop:
    testq   %rdi, %rdi
    jz      .end_half_steps

    # Recompute centre_i1 = src + plane_size + n8 for current src
    movq    %rdx, %rax
    addq    %r15, %rax
    addq    %r11, %rax
    movq    %rax, 16(%rsp)      # store centre_i1

    movq    $1, %r8             # i = 1

.i_loop:
    cmpq    0(%rsp), %r8        # compare i with n-2
    jg      .end_i_loop

    movq    $1, %r9             # j = 1

.j_loop:
    cmpq    0(%rsp), %r9        # compare j with n-2
    jg      .end_j_loop

    # Set up line pointers for this (i,j)
    # rax = centre line (source)
    # r14 = destination line = dst + (rax - src)
    movq    %rcx, %r14
    subq    %rdx, %r14
    addq    %rax, %r14

    # i-1 line = centre - plane_size
    movq    %rax, %rbx
    subq    %r15, %rbx

    # i+1 line = centre + plane_size
    leaq    (%rax,%r15), %rbp

    # j-1 line = centre - n8
    movq    %rax, %r12
    subq    %r11, %r12

    # j+1 line = centre + n8
    leaq    (%rax,%r11), %r13

    movq    $1, %r10            # k = 1

.vector_loop:
    cmpq    24(%rsp), %r10      # compare k with vector_end_k
    jge     .scalar_loop

    # Vector body (4 doubles)
    vmovupd (%rax,%r10,8), %ymm0            # c
    vaddpd  %ymm0, %ymm0, %ymm4             # 2*c

    vmovupd (%rbp,%r10,8), %ymm1            # i+1
    vsubpd  %ymm4, %ymm1, %ymm1             # d_i = i+1 - 2*c
    vmovupd (%rbx,%r10,8), %ymm2            # i-1
    vaddpd  %ymm2, %ymm1, %ymm1             # d_i += i-1

    vmovupd (%r13,%r10,8), %ymm2            # j+1
    vsubpd  %ymm4, %ymm2, %ymm2             # d_j = j+1 - 2*c
    vmovupd (%r12,%r10,8), %ymm3            # j-1
    vaddpd  %ymm3, %ymm2, %ymm2             # d_j += j-1

    vmovupd 8(%rax,%r10,8), %ymm3           # k+1 (shift by 1 element)
    vsubpd  %ymm4, %ymm3, %ymm3             # d_k = k+1 - 2*c
    vmovupd -8(%rax,%r10,8), %ymm4          # k-1
    vaddpd  %ymm4, %ymm3, %ymm3             # d_k += k-1

    vaddpd  %ymm1, %ymm2, %ymm1             # d_i + d_j
    vaddpd  %ymm3, %ymm1, %ymm1             # sum = d_i + d_j + d_k
    vmulpd  %ymm15, %ymm1, %ymm1            # 0.125 * sum
    vaddpd  %ymm0, %ymm1, %ymm1             # c + 0.125*sum
    vmovupd %ymm1, (%r14,%r10,8)            # store

    addq    $4, %r10
    jmp     .vector_loop

.scalar_loop:
    cmpq    8(%rsp), %r10       # compare k with n-1
    jge     .end_k_loop

    # Scalar body (1 double)
    vmovsd  (%rax,%r10,8), %xmm0            # c
    vaddsd  %xmm0, %xmm0, %xmm1             # 2*c

    vmovsd  (%rbp,%r10,8), %xmm2            # i+1
    vsubsd  %xmm1, %xmm2, %xmm2             # d_i = i+1 - 2*c
    vmovsd  (%rbx,%r10,8), %xmm3            # i-1
    vaddsd  %xmm3, %xmm2, %xmm2             # d_i += i-1

    vmovsd  (%r13,%r10,8), %xmm3            # j+1
    vsubsd  %xmm1, %xmm3, %xmm3             # d_j = j+1 - 2*c
    vmovsd  (%r12,%r10,8), %xmm4            # j-1
    vaddsd  %xmm4, %xmm3, %xmm3             # d_j += j-1

    vmovsd  8(%rax,%r10,8), %xmm4           # k+1
    vsubsd  %xmm1, %xmm4, %xmm4             # d_k = k+1 - 2*c
    vmovsd  -8(%rax,%r10,8), %xmm5          # k-1
    vaddsd  %xmm5, %xmm4, %xmm4             # d_k += k-1

    vaddsd  %xmm2, %xmm3, %xmm2             # d_i + d_j
    vaddsd  %xmm4, %xmm2, %xmm2             # sum
    vmulsd  %xmm15, %xmm2, %xmm2            # 0.125 * sum
    vaddsd  %xmm0, %xmm2, %xmm2             # c + 0.125*sum
    vmovsd  %xmm2, (%r14,%r10,8)            # store

    incq    %r10
    jmp     .scalar_loop

.end_k_loop:
    # Next j: advance centre_line by n8
    addq    %r11, %rax
    incq    %r9
    jmp     .j_loop

.end_j_loop:
    # Next i: update centre_i1 in memory
    addq    %r15, 16(%rsp)
    # Load new centre_i1 for next i iteration
    movq    16(%rsp), %rax
    incq    %r8
    jmp     .i_loop

.end_i_loop:
    # Swap src and dst
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .half_step_loop

.end_half_steps:
    # Epilogue
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
