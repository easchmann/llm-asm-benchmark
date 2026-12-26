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

    # Save base pointers:
    # r12 = A (initial source), rbx = B (initial destination)
    movq    %rdx, %r12
    movq    %rcx, %rbx

    # r13 = n
    movq    %rsi, %r13

    # r11 = 1 + ((n - 2) & -4) — end of vector k loop
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # pointer to byte offset for j±1: r9 = 8*n, computed once
    movq    %r13, %rcx
    shlq    $3, %rcx            # rcx = 8*n

    # For each half-step
.Lhalf_step:
    # i loop: i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    cmpq    %r13, %r8
    jge     .Lend_i

    # j loop: j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    cmpq    %r13, %r9
    jge     .Lend_j

    # Compute source line pointer rax = source + 8*((i*n + j)*n)
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %rdx, %rax          # rax = source line (i,j,0)

    # Destination line pointer r14 = dest + same offset
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rbx, %r14

    # Neighbour line pointers
    # rbp = line i-1, rsi = line i+1
    movq    %rax, %rbp
    subq    %r15, %rbp          # i-1 plane
    movq    %rax, %rsi
    addq    %r15, %rsi          # i+1 plane

    # j-1 line: rax - 8*n  (in rdi temporary)
    movq    %rax, %rdi
    subq    %rcx, %rdi          # j-1 line

    # j+1 line: rax + 8*n  (in rbp we already used i-1, so use r10 for this)
    movq    %rax, %r10
    addq    %rcx, %r10

    # k loop, vector part
    movq    $1, %r11
.Lk_vec:
    cmpq    %r11, %r11
    jge     .Lk_scalar

    # Load centre 4 doubles from source at rax+8*k
    vmovupd (%rax,%r11,8), %ymm0

    # d_i = (line i+1) - 2*c + (line i-1)
    vmovupd (%rsi,%r11,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rbp,%r11,8), %ymm1, %ymm1

    # d_j = (line j+1) - 2*c + (line j-1)
    vmovupd (%r10,%r11,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rdi,%r11,8), %ymm2, %ymm2

    # d_k = (k+1) - 2*c + (k-1)
    vmovupd 8(%rax,%r11,8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vmovupd -8(%rax,%r11,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    vaddpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm0, %ymm5, %ymm5

    vmovupd %ymm5, (%r14,%r11,8)

    addq    $4, %r11
    cmpq    %r11, %r11
    jl      .Lk_vec

.Lk_scalar:
    movq    %r13, %rsi          # rsi = n
    cmpq    %rsi, %r11
    jge     .Lend_k

    movsd   (%rax,%r11,8), %xmm0
    # d_i
    movsd   (%rsi,%r11,8), %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    addsd   (%rbp,%r11,8), %xmm1
    # d_j
    movsd   (%r10,%r11,8), %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    addsd   (%rdi,%r11,8), %xmm2
    # d_k
    movsd   8(%rax,%r11,8), %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addsd   -8(%rax,%r11,8), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%r11,8)

    incq    %r11
    jmp     .Lk_scalar

.Lend_k:
    incq    %r9
    jmp     .Lj_loop

.Lend_j:
    incq    %r8
    jmp     .Li_loop

.Lend_i:
    # swap source and destination
    movq    %rdx, %rcx
    movq    %rbx, %rdx
    movq    %rcx, %rbx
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
