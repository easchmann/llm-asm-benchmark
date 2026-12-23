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

    # rdi = 2 * tsteps (half-steps)
    addq    %rdi, %rdi

    # Load 0.125 into ymm15
    vbroadcastsd .Lcoef(%rip), %ymm15

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # r11 = 1 + ((n - 2) & -4)  -- end of vector k loop
    leaq    -2(%rsi), %rcx
    andq    $-4, %rcx
    leaq    1(%rcx), %r11

    # For each half-step
.Lhalf_step:
    # i loop: i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    cmpq    %rsi, %r8
    jge     .Lend_i

    # j loop: j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    cmpq    %rsi, %r9
    jge     .Lend_j

    # Compute source line pointer rax = A + 8*((i*n + j)*n)  (or B depending on rdx)
    movq    %r8, %rax        # i
    imulq   %rsi, %rax       # i*n
    addq    %r9, %rax        # i*n + j
    imulq   %rsi, %rax       # (i*n + j)*n
    shlq    $3, %rax         # *8
    addq    %rdx, %rax       # + source base

    # Destination line pointer r14 = destination + same offset
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # Line pointers for neighbours
    # rbx = line i-1 (same j)
    movq    %rax, %rbx
    subq    %r15, %rbx

    # rbp = line i+1
    movq    %rax, %rbp
    addq    %r15, %rbp

    # r12 = line j-1 (same i)
    movq    %r8, %r12
    imulq   %rsi, %r12       # i*n
    leaq    -1(%r9), %rcx   # j-1
    addq    %rcx, %r12      # i*n + (j-1)
    imulq   %rsi, %r12      # (i*n + j-1)*n
    shlq    $3, %r12        # *8
    addq    %rdx, %r12      # + source base

    # r13 = line j+1
    movq    %r8, %r13
    imulq   %rsi, %r13       # i*n
    leaq    1(%r9), %rcx    # j+1
    addq    %rcx, %r13      # i*n + (j+1)
    imulq   %rsi, %r13      # (i*n + j+1)*n
    shlq    $3, %r13        # *8
    addq    %rdx, %r13      # + source base

    # k loop, vector part: k from 1 to r11-1 step 4
    movq    $1, %r10
.Lk_vec:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    # Load centre 4 doubles from source at rax+8*k
    vmovupd (%rax,%r10,8), %ymm0

    # d_i = (line i+1) - 2*c + (line i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1    # line i+1 - c
    vsubpd  %ymm0, %ymm1, %ymm1    # - c  -> line i+1 - 2c
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1  # + line i-1

    # d_j = (line j+1) - 2*c + (line j-1)
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2

    # d_k = (k+1) - 2*c + (k-1)
    vmovupd 8(%rax,%r10,8), %ymm3   # k+1
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4  # k-1
    vaddpd  %ymm4, %ymm3, %ymm3

    # result = c + 0.125*(d_i + d_j + d_k)
    vaddpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm0, %ymm5, %ymm5

    # store to destination
    vmovupd %ymm5, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:
    cmpq    %rsi, %r10
    jge     .Lend_k

    # scalar: one element
    movsd   (%rax,%r10,8), %xmm0
    # d_i
    movsd   (%rbp,%r10,8), %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    addsd   (%rbx,%r10,8), %xmm1
    # d_j
    movsd   (%r13,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    addsd   (%r12,%r10,8), %xmm2
    # d_k
    movsd   8(%rax,%r10,8), %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addsd   -8(%rax,%r10,8), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar

.Lend_k:
    incq    %r9
    jmp     .Lj_loop

.Lend_j:
    incq    %r8
    jmp     .Li_loop

.Lend_i:
    # swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
.Lcoef:
    .double 0.125
