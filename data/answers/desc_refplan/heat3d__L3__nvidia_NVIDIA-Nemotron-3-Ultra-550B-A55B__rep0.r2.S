.section .rodata
.align 32
.LC0:
    .quad 0x3FC0000000000000      # 0.125 as double

.section .text
.align 16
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
    subq    $48, %rsp             # 48 bytes for locals (aligned to 16)

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Half-step counter = 2 * tsteps
    shlq    $1, %rdi              # rdi = 2*tsteps

    # Compute constants and store on stack
    movq    %rsi, %rax
    shlq    $3, %rax              # rax = 8*n
    movq    %rax, (%rsp)          # [rsp] = 8*n

    leaq    -1(%rsi), %rax        # rax = n-1
    movq    %rax, 8(%rsp)         # [rsp+8] = n-1

    # r15 = 8*n*n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # vector_end = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, 16(%rsp)        # [rsp+16] = vector_end

    # Load 0.125 into ymm15
    vmovsd  .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.half_step_loop:
    # i loop (r8 = i)
    movq    $1, %r8
.i_loop:
    # Check i < n-1
    movq    8(%rsp), %rax         # n-1
    cmpq    %rax, %r8
    jge     .i_loop_end

    # Compute src_i = rdx + i*r15
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax            # rax = src_i

    # Compute dst_i = rcx + i*r15
    movq    %r8, %r14
    imulq   %r15, %r14
    addq    %rcx, %r14            # r14 = dst_i

    # Initialize j=1: rax = src_i + 8*n, r14 = dst_i + 8*n
    movq    (%rsp), %r11          # r11 = 8*n
    addq    %r11, %rax
    addq    %r11, %r14

    # j loop (r9 = j)
    movq    $1, %r9
.j_loop:
    # Check j < n-1
    movq    8(%rsp), %r10         # r10 = n-1 (temporary)
    cmpq    %r10, %r9
    jge     .j_loop_end

    # Set up the six line pointers for current (i,j)
    # rax = center (source line)
    # r14 = destination line
    leaq    (%rax,%r15), %rbp     # rbp = i+1 line
    movq    %rax, %rbx
    subq    %r15, %rbx            # rbx = i-1 line
    leaq    (%rax,%r11), %r13     # r13 = j+1 line
    movq    %rax, %r12
    subq    %r11, %r12            # r12 = j-1 line

    # Load vector_end for k loop
    movq    16(%rsp), %r11        # r11 = vector_end

    # k vector loop (r10 = k)
    movq    $1, %r10
.k_vector_loop:
    cmpq    %r11, %r10
    jge     .k_vector_loop_end

    # Vector body (4 doubles)
    vmovupd (%rax,%r10,8), %ymm0          # center
    vaddpd  %ymm0, %ymm0, %ymm4           # ymm4 = 2*center

    # d_i
    vmovupd (%rbp,%r10,8), %ymm1          # i+1
    vmovupd (%rbx,%r10,8), %ymm2          # i-1
    vaddpd  %ymm2, %ymm1, %ymm1           # i+1 + i-1
    vsubpd  %ymm4, %ymm1, %ymm1           # d_i = (i+1+i-1) - 2*center

    # d_j
    vmovupd (%r13,%r10,8), %ymm2          # j+1
    vmovupd (%r12,%r10,8), %ymm3          # j-1
    vaddpd  %ymm3, %ymm2, %ymm2           # j+1 + j-1
    vsubpd  %ymm4, %ymm2, %ymm2           # d_j

    # d_k - FIXED: offsets are 8 and -8 bytes (1 double), not 32/-32
    vmovupd 8(%rax,%r10,8), %ymm3         # k+1
    vmovupd -8(%rax,%r10,8), %ymm5        # k-1
    vaddpd  %ymm5, %ymm3, %ymm3           # k+1 + k-1
    vsubpd  %ymm4, %ymm3, %ymm3           # d_k

    # sum = d_i + d_j + d_k
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)          # store to dest

    addq    $4, %r10
    jmp     .k_vector_loop
.k_vector_loop_end:

    # k scalar loop
    movq    8(%rsp), %r11         # r11 = n-1
.k_scalar_loop:
    cmpq    %r11, %r10
    jge     .k_scalar_loop_end

    vmovsd  (%rax,%r10,8), %xmm0          # center
    vaddsd  %xmm0, %xmm0, %xmm4           # xmm4 = 2*center

    # d_i
    vmovsd  (%rbp,%r10,8), %xmm1          # i+1
    vmovsd  (%rbx,%r10,8), %xmm2          # i-1
    vaddsd  %xmm2, %xmm1, %xmm1           # i+1 + i-1
    vsubsd  %xmm4, %xmm1, %xmm1           # d_i

    # d_j
    vmovsd  (%r13,%r10,8), %xmm2          # j+1
    vmovsd  (%r12,%r10,8), %xmm3          # j-1
    vaddsd  %xmm3, %xmm2, %xmm2           # j+1 + j-1
    vsubsd  %xmm4, %xmm2, %xmm2           # d_j

    # d_k
    vmovsd  8(%rax,%r10,8), %xmm3         # k+1
    vmovsd  -8(%rax,%r10,8), %xmm5        # k-1
    vaddsd  %xmm5, %xmm3, %xmm3           # k+1 + k-1
    vsubsd  %xmm4, %xmm3, %xmm3           # d_k

    # sum = d_i + d_j + d_k
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r10,8)          # store to dest

    incq    %r10
    jmp     .k_scalar_loop
.k_scalar_loop_end:

    # Next j: increment rax, r14 by 8*n; update pointers
    incq    %r9
    movq    (%rsp), %r11          # r11 = 8*n
    addq    %r11, %rax
    addq    %r11, %r14
    jmp     .j_loop
.j_loop_end:

    # Next i
    incq    %r8
    jmp     .i_loop
.i_loop_end:

    # Swap source and destination for next half-step
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    # Decrement half-step counter
    decq    %rdi
    jnz     .half_step_loop

.done:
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
