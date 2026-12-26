    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2*tsteps (half-steps)
    addq    %rdi, %rdi

    # r15 = 8*n*n  (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # load 0.125 into ymm15
    vbroadcastsd .Lconst_125(%rip), %ymm15

    # r11 = 1 + ((n-2) & ~3)  -> end of vector range
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11

half_step_loop:
    # r8 = i = 1
    movq    $1, %r8

i_loop:
    # while i < n-1
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jge     i_done

    # r9 = j = 1
    movq    $1, %r9

j_loop:
    # while j < n-1
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     j_done

    # Compute offset for (i,j): ((i*n + j)*n)*8
    movq    %r8, %r10
    imulq   %rsi, %r10          # i*n
    addq    %r9, %r10           # i*n + j
    imulq   %rsi, %r10          # (i*n+j)*n
    shlq    $3, %r10            # *8 bytes

    # Source line = rdx + offset
    leaq    (%rdx,%r10), %rax   # rax = source line (i,j,0)
    # Dest line = rcx + offset
    leaq    (%rcx,%r10), %r14   # r14 = dest line (i,j,0)

    # i-1 and i+1 lines
    movq    %rax, %rbx
    subq    %r15, %rbx          # i-1
    movq    %rax, %rbp
    addq    %r15, %rbp          # i+1

    # j-1 and j+1 lines: compute 8*n temporarily
    movq    %rsi, %r10
    shlq    $3, %r10            # r10 = 8*n
    movq    %rax, %r12
    subq    %r10, %r12          # j-1
    movq    %rax, %r13
    addq    %r10, %r13          # j+1

    # k = 1
    movq    $1, %r10

    # Vector loop: while k < r11
vector_loop:
    cmpq    %r11, %r10
    jge     scalar_loop

    # c = center at (%rax,%r10,8)
    vmovupd (%rax,%r10,8), %ymm2
    vaddpd  %ymm2, %ymm2, %ymm3    # 2*c

    # d_i = up + down - 2*c
    vmovupd (%rbp,%r10,8), %ymm0
    vmovupd (%rbx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vsubpd  %ymm3, %ymm0, %ymm0

    # d_j = right + left - 2*c
    vmovupd (%r13,%r10,8), %ymm4
    vmovupd (%r12,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vsubpd  %ymm3, %ymm4, %ymm4

    # d_k = c_next + c_prev - 2*c
    vmovupd 8(%rax,%r10,8), %ymm1
    vmovupd -8(%rax,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1

    # total = d_i + d_j + d_k
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0

    # result = c + 0.125 * total
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # store to dest
    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     vector_loop

scalar_loop:
    cmpq    %rsi, %r10
    jge     k_done

    # scalar computation
    movsd   (%rax,%r10,8), %xmm1   # c
    movsd   %xmm1, %xmm5           # keep c copy
    addsd   %xmm1, %xmm1           # 2*c

    # d_i
    movsd   (%rbp,%r10,8), %xmm0
    addsd   (%rbx,%r10,8), %xmm0
    subsd   %xmm1, %xmm0

    # d_j
    movsd   (%r13,%r10,8), %xmm2
    addsd   (%r12,%r10,8), %xmm2
    subsd   %xmm1, %xmm2

    # d_k
    movsd   8(%rax,%r10,8), %xmm3
    addsd   -8(%rax,%r10,8), %xmm3
    subsd   %xmm1, %xmm3

    # result
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    mulsd   .Lconst_125(%rip), %xmm0
    addsd   %xmm5, %xmm0

    movsd   %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     scalar_loop

k_done:
    incq    %r9
    jmp     j_loop

j_done:
    incq    %r8
    jmp     i_loop

i_done:
    # swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     half_step_loop

    # epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Lconst_125:
    .double 0.125

    .size heat3d, .-heat3d
