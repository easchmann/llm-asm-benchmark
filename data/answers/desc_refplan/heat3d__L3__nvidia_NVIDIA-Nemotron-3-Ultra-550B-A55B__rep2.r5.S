.section .rodata
.align 32
const_0_125:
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

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Half-step counter = 2 * tsteps
    shlq    $1, %rdi

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # r11 = vec_end = 1 + ((n - 2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11

    # Load 0.125 into ymm15 (broadcast to all 4 lanes)
    vbroadcastsd const_0_125(%rip), %ymm15

half_step_loop:
    # rdx = source base, rcx = dest base
    # i loop from 1 to n-2
    movq    $1, %r8

i_loop:
    # Check i < n-1
    movq    %rsi, %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     i_loop_end

    # j loop from 1 to n-2
    movq    $1, %r9

j_loop:
    # Check j < n-1
    movq    %rsi, %rax
    decq    %rax
    cmpq    %rax, %r9
    jge     j_loop_end

    # Compute source line pointer rax = rdx + 8*((i*n + j)*n)
    movq    %r8, %rax
    imulq   %rsi, %rax          # i*n
    addq    %r9, %rax           # +j
    imulq   %rsi, %rax          # *n
    shlq    $3, %rax            # *8
    addq    %rdx, %rax          # + source base

    # Compute dest line pointer r14 = rcx + same offset
    movq    %r8, %r14
    imulq   %rsi, %r14
    addq    %r9, %r14
    imulq   %rsi, %r14
    shlq    $3, %r14
    addq    %rcx, %r14

    # rbx = rax - r15 (i-1 line)
    movq    %rax, %rbx
    subq    %r15, %rbx

    # rbp = rax + r15 (i+1 line)
    movq    %rax, %rbp
    addq    %r15, %rbp

    # 8*n in r10
    leaq    (,%rsi,8), %r10

    # r12 = rax - 8*n (j-1 line)
    movq    %rax, %r12
    subq    %r10, %r12

    # r13 = rax + 8*n (j+1 line)
    movq    %rax, %r13
    addq    %r10, %r13

    # Vector loop over k: r10 used as k index, start at 1
    movq    $1, %r10

vector_loop:
    cmpq    %r11, %r10
    jge     vector_loop_end

    # AVX computation for 4 elements at k = r10
    vmovupd (%rax,%r10,8), %ymm0            # c
    vmovupd (%rbp,%r10,8), %ymm1            # ip1
    vmovupd (%rbx,%r10,8), %ymm2            # im1
    vaddpd  %ymm1, %ymm2, %ymm1             # ip1+im1
    vmovapd %ymm0, %ymm2
    vaddpd  %ymm2, %ymm2, %ymm2             # 2c
    vsubpd  %ymm2, %ymm1, %ymm1             # d_i = (ip1+im1) - 2c

    vmovupd (%r13,%r10,8), %ymm2            # jp1
    vmovupd (%r12,%r10,8), %ymm3            # jm1
    vaddpd  %ymm2, %ymm3, %ymm2             # jp1+jm1
    vmovapd %ymm0, %ymm3
    vaddpd  %ymm3, %ymm3, %ymm3             # 2c
    vsubpd  %ymm3, %ymm2, %ymm2             # d_j = (jp1+jm1) - 2c

    vmovupd 8(%rax,%r10,8), %ymm3           # kp1
    vmovupd -8(%rax,%r10,8), %ymm4          # km1
    vaddpd  %ymm3, %ymm4, %ymm3             # kp1+km1
    vmovapd %ymm0, %ymm4
    vaddpd  %ymm4, %ymm4, %ymm4             # 2c
    vsubpd  %ymm4, %ymm3, %ymm3             # d_k = (kp1+km1) - 2c

    vaddpd  %ymm1, %ymm2, %ymm1             # d_i + d_j
    vaddpd  %ymm1, %ymm3, %ymm1             # + d_k
    vmulpd  %ymm1, %ymm15, %ymm1            # 0.125 * sum
    vaddpd  %ymm0, %ymm1, %ymm0             # result in ymm0
    vmovupd %ymm0, (%r14,%r10,8)            # store

    addq    $4, %r10
    jmp     vector_loop

vector_loop_end:
    # Scalar loop: r11 = n-1 (limit), r10 starts at vec_end
    movq    %rsi, %r11
    decq    %r11                    # r11 = n-1

scalar_loop:
    cmpq    %r11, %r10
    jge     scalar_loop_end

    # Scalar computation for one element at k = r10
    vmovsd  (%rax,%r10,8), %xmm0            # c
    vmovsd  (%rbp,%r10,8), %xmm1            # ip1
    vmovsd  (%rbx,%r10,8), %xmm2            # im1
    vaddsd  %xmm1, %xmm2, %xmm1             # ip1+im1
    vmovapd %xmm0, %xmm2
    vaddsd  %xmm2, %xmm2, %xmm2             # 2c
    vsubsd  %xmm2, %xmm1, %xmm1             # d_i = (ip1+im1) - 2c

    vmovsd  (%r13,%r10,8), %xmm2            # jp1
    vmovsd  (%r12,%r10,8), %xmm3            # jm1
    vaddsd  %xmm2, %xmm3, %xmm2             # jp1+jm1
    vmovapd %xmm0, %xmm3
    vaddsd  %xmm3, %xmm3, %xmm3             # 2c
    vsubsd  %xmm3, %xmm2, %xmm2             # d_j = (jp1+jm1) - 2c

    vmovsd  8(%rax,%r10,8), %xmm3           # kp1
    vmovsd  -8(%rax,%r10,8), %xmm4          # km1
    vaddsd  %xmm3, %xmm4, %xmm3             # kp1+km1
    vmovapd %xmm0, %xmm4
    vaddsd  %xmm4, %xmm4, %xmm4             # 2c
    vsubsd  %xmm4, %xmm3, %xmm3             # d_k = (kp1+km1) - 2c

    vaddsd  %xmm1, %xmm2, %xmm1             # d_i + d_j
    vaddsd  %xmm1, %xmm3, %xmm1             # + d_k
    vmulsd  %xmm1, %xmm15, %xmm1            # 0.125 * sum
    vaddsd  %xmm0, %xmm1, %xmm0             # result in xmm0
    vmovsd  %xmm0, (%r14,%r10,8)            # store

    incq    %r10
    jmp     scalar_loop

scalar_loop_end:
    incq    %r9
    jmp     j_loop

j_loop_end:
    incq    %r8
    jmp     i_loop

i_loop_end:
    # Swap source and destination
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    # Next half-step
    decq    %rdi
    jnz     half_step_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
