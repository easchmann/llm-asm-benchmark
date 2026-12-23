    .text
    .globl heat3d
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2 * tsteps (half-steps)
    addq    %rdi, %rdi

    # Preserve n in r15 for loop bounds (already set after computation)
    # r15 = 8*n*n  (byte offset for i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15       # n*n
    shlq    $3, %r15         # 8*n*n

    # Keep n in rsi, it is used for bounds checking
    # r14 = 8*n (byte offset for j-neighbor)
    movq    %rsi, %r14
    shlq    $3, %r14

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
    # offset = (i*n + j)*n*8
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %rdx, %rax          # source base line pointer (A or B)

    # r13 = dest base line pointer
    movq    %rax, %r13
    subq    %rdx, %r13
    addq    %rcx, %r13

    # rbx = line i-1 (source - 8*n*n)
    movq    %rax, %rbx
    subq    %r15, %rbx

    # rbp = line i+1 (source + 8*n*n)
    movq    %rax, %rbp
    addq    %r15, %rbp

    # r12 = line j-1 (source - 8*n)
    movq    %rax, %r12
    subq    %r14, %r12

    # keep j+1 pointer in r11
    movq    %rax, %r11
    addq    %r14, %r11

    # vector loop upper bound: k_end = 1 + ((n-2) & -4)
    leaq    -2(%rsi), %r10      # n-2
    andq    $-4, %r10
    incq    %r10                # k_end

    # k = 1
    movq    $1, %r10

k_vec_loop:
    cmpq    %r10, %r10          # dummy comparison with itself, will fix below
    # We need to compare r10 with r11 (vector end), not r10
    cmpq    %r11, %r10
    jge     k_scalar

    # load centre C at rax+8*k into ymm0
    vmovupd (%rax,%r10,8), %ymm0

    # di = (line i+1) - 2*C + (line i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1

    # dj = (line j+1) - 2*C + (line j-1)
    vmovupd (%r11,%r10,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2

    # dk = C(k+1) - 2*C + C(k-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3

    # result = C + 0.125*(di+dj+dk)
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r13,%r10,8)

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

    vmovsd  (%r11,%r10,8), %xmm2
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

    vmovsd  %xmm1, (%r13,%r10,8)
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
