    .text
    .globl heat3d
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2 * tsteps  (half-steps)
    addq    %rdi, %rdi

    # r15 = 8 * n * n
    imulq   %rsi, %rsi
    shlq    $3, %rsi
    movq    %rsi, %r15

    # load 0.125 into ymm15
    vbroadcastsd .Lhalf, %ymm15

halfstep_loop:
    # r8 = i
    movq    $1, %r8

i_loop:
    cmpq    %rsi, %r8
    jge     i_done

    # r9 = j
    movq    $1, %r9

j_loop:
    cmpq    %rsi, %r9
    jge     j_done

    # compute base offset of (i,j,0) into rax
    # offset = (i*n + j)*n*8   (n in rsi)
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %rdx, %rax          # source base line pointer

    # r14 = dest base line pointer
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # rbx = line i-1
    movq    %rax, %rbx
    subq    %r15, %rbx

    # rbp = line i+1
    movq    %rax, %rbp
    addq    %r15, %rbp

    # r12 = line j-1 (8*n bytes)
    movq    %rax, %r12
    movq    %rsi, %r10          # r10 = n
    shlq    $3, %r10            # r10 = 8*n
    subq    %r10, %r12

    # r13 = line j+1
    movq    %rax, %r13
    addq    %r10, %r13

    # vector loop upper bound: k_end = 1 + ((n-2) & -4)
    leaq    -2(%rsi), %r10      # n-2
    andq    $-4, %r10
    incq    %r10                # k_end
    movq    %r10, %r11

    # k = 1
    movq    $1, %r10

k_vec_loop:
    cmpq    %r11, %r10
    jge     k_scalar

    # load centre C at rax+8*k
    vmovupd (%rax,%r10,8), %ymm0
    vmovupd %ymm0, %ymm1

    # di = (line i+1) - 2*C + (line i-1)
    vmovupd (%rbp,%r10,8), %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2
    vfmadd231pd %ymm1, %ymm15, %ymm2   # equal to add 0.125*(...)? No; we'll use explicit later.
    # Actually we'll compute d_i separately as shown: (up - 2C + down)
    vmovupd (%rbp,%r10,8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%rbx,%r10,8), %ymm3, %ymm3
    # ymm3 = d_i

    # dj = (line j+1) - 2C + (line j-1)
    vmovupd (%r13,%r10,8), %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vaddpd  (%r12,%r10,8), %ymm4, %ymm4
    # ymm4 = d_j

    # dk = C(k+1) - 2C + C(k-1)
    vmovupd 8(%rax,%r10,8), %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vaddpd  -8(%rax,%r10,8), %ymm5, %ymm5
    # ymm5 = d_k

    # result = C + 0.125*(di+dj+dk)
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3

    vmovupd %ymm3, (%r14,%r10,8)

    addq    $4, %r10
    jmp     k_vec_loop

k_scalar:
    cmpq    %rsi, %r10        # n-1 as upper bound
    jge     k_done

    # scalar element
    vmovsd  (%rax,%r10,8), %xmm0
    vmovsd  (%rbp,%r10,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rbx,%r10,8), %xmm1, %xmm1

    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r12,%r10,8), %xmm2, %xmm2

    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r14,%r10,8)
    incq    %r10
    jmp     k_scalar

k_done:
    incq    %r9
    jmp     j_loop

j_done:
    incq    %r8
    jmp     i_loop

i_done:
    # swap source/dest pointers
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     halfstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Lhalf:
    .double 0.125
