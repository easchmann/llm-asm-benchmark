.section .rodata
.align 8
.LC0:
    .double 0.125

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
    subq    $48, %rsp            # space for src_i_base, dst_i_base, stride_j, vector_end, n_minus_1

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute stride_i = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15             # %r15 = 8*n*n

    # Compute stride_j = 8 * n
    leaq    (%rsi,%rsi,2), %r11  # r11 = 3*n (temporary)
    salq    $3, %r11             # r11 = 24*n? Wait, 8*n = n*8. Let's do: mov %rsi, %r11; salq $3, %r11
    movq    %rsi, %r11
    salq    $3, %r11             # %r11 = 8*n
    movq    %r11, 16(%rsp)       # store stride_j

    # Compute vector_end = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, 24(%rsp)       # store vector_end

    # Compute n_minus_1 = n - 1
    leaq    -1(%rsi), %rax
    movq    %rax, 32(%rsp)       # store n_minus_1

    # half_steps = 2 * tsteps
    salq    $1, %rdi             # %rdi = 2*tsteps

    # Broadcast 0.125 to ymm15
    vbroadcastsd .LC0(%rip), %ymm15

.L_half_step_loop:
    # Compute initial line pointers for i=1, j=1
    # src_line = rdx + 8*n + stride_i
    leaq    (%rdx,%rsi,8), %rax
    addq    %r15, %rax
    # dst_line = rcx + 8*n + stride_i
    leaq    (%rcx,%rsi,8), %r14
    addq    %r15, %r14

    movq    %rax, (%rsp)         # store src_i_base
    movq    %r14, 8(%rsp)        # store dst_i_base

    movq    $1, %r8              # i = 1

.L_i_loop:
    # Load current i-line base for j=1
    movq    (%rsp), %rax
    movq    8(%rsp), %r14

    # i-1 and i+1 lines for current j
    movq    %rax, %rbx
    subq    %r15, %rbx           # rbx = rax - stride_i
    movq    %rax, %rbp
    addq    %r15, %rbp           # rbp = rax + stride_i

    # Load stride_j
    movq    16(%rsp), %r11       # r11 = stride_j

    movq    $1, %r9              # j = 1

    # j-1 and j+1 lines for j=1
    movq    %rax, %r12
    subq    %r11, %r12           # r12 = rax - stride_j
    movq    %rax, %r13
    addq    %r11, %r13           # r13 = rax + stride_j

.L_j_loop:
    # Load vector_end
    movq    24(%rsp), %r11       # r11 = vector_end

    movq    $1, %r10             # k = 1

.L_k_vector_loop:
    cmpq    %r11, %r10
    jge     .L_k_scalar_loop

    # Vector body (4 doubles)
    vmovupd (%rax,%r10,8), %ymm0           # c
    vmovupd (%rbp,%r10,8), %ymm1           # i+1
    vmovupd (%rbx,%r10,8), %ymm2           # i-1
    vaddpd  %ymm0, %ymm0, %ymm3            # 2c
    vsubpd  %ymm3, %ymm1, %ymm1            # i+1 - 2c
    vaddpd  %ymm2, %ymm1, %ymm1            # d_i

    vmovupd (%r13,%r10,8), %ymm2           # j+1
    vmovupd (%r12,%r10,8), %ymm3           # j-1
    vaddpd  %ymm0, %ymm0, %ymm4            # 2c
    vsubpd  %ymm4, %ymm2, %ymm2            # j+1 - 2c
    vaddpd  %ymm3, %ymm2, %ymm2            # d_j

    vmovupd 8(%rax,%r10,8), %ymm3          # k+1
    vmovupd -8(%rax,%r10,8), %ymm4         # k-1
    vaddpd  %ymm0, %ymm0, %ymm5            # 2c
    vsubpd  %ymm5, %ymm3, %ymm3            # k+1 - 2c
    vaddpd  %ymm4, %ymm3, %ymm3            # d_k

    vaddpd  %ymm2, %ymm1, %ymm1            # d_i + d_j
    vaddpd  %ymm3, %ymm1, %ymm1            # + d_k
    vmulpd  %ymm15, %ymm1, %ymm1           # *0.125
    vaddpd  %ymm1, %ymm0, %ymm0            # c + ...
    vmovupd %ymm0, (%r14,%r10,8)           # store

    addq    $4, %r10
    jmp     .L_k_vector_loop

.L_k_scalar_loop:
    # Load n_minus_1
    movq    32(%rsp), %r11       # r11 = n-1

.L_scalar_loop:
    cmpq    %r11, %r10
    jge     .L_j_loop_end

    # Scalar body (1 double)
    vmovsd  (%rax,%r10,8), %xmm0           # c
    vmovsd  (%rbp,%r10,8), %xmm1           # i+1
    vmovsd  (%rbx,%r10,8), %xmm2           # i-1
    vaddsd  %xmm0, %xmm0, %xmm3            # 2c
    vsubsd  %xmm3, %xmm1, %xmm1            # i+1 - 2c
    vaddsd  %xmm2, %xmm1, %xmm1            # d_i

    vmovsd  (%r13,%r10,8), %xmm2           # j+1
    vmovsd  (%r12,%r10,8), %xmm3           # j-1
    vaddsd  %xmm0, %xmm0, %xmm4            # 2c
    vsubsd  %xmm4, %xmm2, %xmm2            # j+1 - 2c
    vaddsd  %xmm3, %xmm2, %xmm2            # d_j

    vmovsd  8(%rax,%r10,8), %xmm3          # k+1
    vmovsd  -8(%rax,%r10,8), %xmm4         # k-1
    vaddsd  %xmm0, %xmm0, %xmm5            # 2c
    vsubsd  %xmm5, %xmm3, %xmm3            # k+1 - 2c
    vaddsd  %xmm4, %xmm3, %xmm3            # d_k

    vaddsd  %xmm2, %xmm1, %xmm1            # d_i + d_j
    vaddsd  %xmm3, %xmm1, %xmm1            # + d_k
    vmulsd  %xmm15, %xmm1, %xmm1           # *0.125
    vaddsd  %xmm1, %xmm0, %xmm0            # c + ...
    vmovsd  %xmm0, (%r14,%r10,8)           # store

    addq    $1, %r10
    jmp     .L_scalar_loop

.L_j_loop_end:
    addq    $1, %r9              # j++

    # Advance to next j: add 8*n to all line pointers
    leaq    (%rax,%rsi,8), %rax
    leaq    (%r14,%rsi,8), %r14
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%rbp,%rsi,8), %rbp

    # Recompute j-1 and j+1 lines for new j using stride_j
    movq    16(%rsp), %r11       # r11 = stride_j
    movq    %rax, %r12
    subq    %r11, %r12           # r12 = rax - stride_j
    movq    %rax, %r13
    addq    %r11, %r13           # r13 = rax + stride_j

    # Load n_minus_1 for loop condition
    movq    32(%rsp), %r11       # r11 = n-1
    cmpq    %r11, %r9
    jl      .L_j_loop

.L_i_loop_end:
    addq    $1, %r8              # i++

    # Update i-line bases for next i
    addq    %r15, (%rsp)
    addq    %r15, 8(%rsp)

    # Load n_minus_1 for loop condition
    movq    32(%rsp), %r11       # r11 = n-1
    cmpq    %r11, %r8
    jl      .L_i_loop

    # End of half-step: swap source and destination bases
    xchgq   %rdx, %rcx
    subq    $1, %rdi
    jnz     .L_half_step_loop

    # Epilogue
    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
