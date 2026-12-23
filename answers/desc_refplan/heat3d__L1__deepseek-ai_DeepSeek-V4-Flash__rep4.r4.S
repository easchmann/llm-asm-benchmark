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

    # save n in rbx
    movq    %rsi, %rbx

    # rbp = 8*n*n (bytes per i-plane)
    imulq   %rsi, %rsi          # rsi = n*n
    shlq    $3, %rsi            # rsi = 8*n*n
    movq    %rsi, %rbp

    # r13 = 8*n (bytes per j-line)
    movq    %rbx, %r13
    shlq    $3, %r13

    # r11 = 1 + ((n - 2) & -4)  // vector limit
    movq    %rbx, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11

    # Broadcast 0.125 into ymm15
    vbroadcastsd .Lcst(%rip), %ymm15

.Lhalfstep:
    # Loop i = 1 .. n-2
    movq    $1, %r8
.Liloop:
    cmpq    %rbx, %r8
    jge     .Ldone_i

    # Loop j = 1 .. n-2
    movq    $1, %r9
.Ljloop:
    cmpq    %rbx, %r9
    jge     .Ldone_j

    # Compute source offset = ((i*n + j)*n)*8
    movq    %r8, %rax
    imulq   %rbx, %rax           # i*n
    addq    %r9, %rax            # i*n + j
    imulq   %rbx, %rax           # (i*n + j)*n
    shlq    $3, %rax             # *8

    # r14 = source line (i,j,0)
    # r15 = dest   line (i,j,0)
    leaq    (%rdx,%rax), %r14
    leaq    (%rcx,%rax), %r15

    # Line pointers:
    # r12 = i+1 plane
    # r10 = i-1 plane
    # rsi = j-1 plane (reuse rsi since we no longer need n*n)
    # rdi = j+1 plane (but we need rdi for loop count, so use different regs)
    # Use rsi, rdi for line pointers since they're free
    movq    %r14, %r12
    addq    %rbp, %r12           # r14 + 8*n*n = i+1

    movq    %r14, %r10
    subq    %rbp, %r10           # r14 - 8*n*n = i-1

    movq    %r14, %rsi
    subq    %r13, %rsi           # r14 - 8*n = j-1

    movq    %r14, %rdi
    addq    %r13, %rdi           # r14 + 8*n = j+1

    # Loop over k: 1 .. n-2
    movq    $1, %rax
.Lkloop:
    cmpq    %r11, %rax
    jge     .Lkscalar

    # Vector part: 4 elements at k, k+1, k+2, k+3
    vmovupd (%r14,%rax,8), %ymm0    # c
    vmovupd (%r10,%rax,8), %ymm1     # i-1
    vmovupd (%r12,%rax,8), %ymm2    # i+1
    vaddpd  %ymm1, %ymm2, %ymm1     # i-1 + i+1
    vaddpd  %ymm0, %ymm0, %ymm2     # 2*c
    vsubpd  %ymm2, %ymm1, %ymm1     # d_i

    vmovupd (%rsi,%rax,8), %ymm2     # j-1
    vmovupd (%rdi,%rax,8), %ymm3    # j+1
    vaddpd  %ymm2, %ymm3, %ymm2     # j-1 + j+1
    vaddpd  %ymm0, %ymm0, %ymm3     # 2*c
    vsubpd  %ymm3, %ymm2, %ymm2     # d_j

    vmovupd 8(%r14,%rax,8), %ymm3   # k+1
    vmovupd -8(%r14,%rax,8), %ymm4  # k-1
    vaddpd  %ymm3, %ymm4, %ymm3     # k+1 + k-1
    vaddpd  %ymm0, %ymm0, %ymm4     # 2*c
    vsubpd  %ymm4, %ymm3, %ymm3     # d_k

    vmulpd  %ymm15, %ymm1, %ymm1    # 0.125*d_i
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125*d_j
    vmulpd  %ymm15, %ymm3, %ymm3    # 0.125*d_k
    vaddpd  %ymm0, %ymm1, %ymm0     # c + 0.125*d_i
    vaddpd  %ymm0, %ymm2, %ymm0     # + 0.125*d_j
    vaddpd  %ymm0, %ymm3, %ymm0     # + 0.125*d_k
    vmovupd %ymm0, (%r15,%rax,8)    # store to dest

    addq    $4, %rax
    jmp     .Lkloop

.Lkscalar:
    # scalar part: process one element at a time
    cmpq    %rbx, %rax
    jge     .Ldone_k

    # c = A[i][j][k]
    movsd   (%r14,%rax,8), %xmm0

    # d_i = A[i+1] - 2c + A[i-1]
    movsd   (%r12,%rax,8), %xmm2    # i+1
    addsd   (%r10,%rax,8), %xmm2    # + i-1
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1            # 2c
    subsd   %xmm1, %xmm2            # d_i
    movsd   %xmm2, %xmm4            # save d_i

    # d_j = A[i][j+1] - 2c + A[i][j-1]
    movsd   (%rdi,%rax,8), %xmm2    # j+1
    addsd   (%rsi,%rax,8), %xmm2    # + j-1
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1            # 2c
    subsd   %xmm1, %xmm2            # d_j
    movsd   %xmm2, %xmm5            # save d_j

    # d_k = A[i][j][k+1] - 2c + A[i][j][k-1]
    movsd   8(%r14,%rax,8), %xmm2   # k+1
    addsd   -8(%r14,%rax,8), %xmm2  # + k-1
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1            # 2c
    subsd   %xmm1, %xmm2            # d_k

    # sum all d's
    addsd   %xmm4, %xmm2            # d_k + d_i
    addsd   %xmm5, %xmm2            # + d_j
    mulsd   %xmm15, %xmm2           # * 0.125
    addsd   %xmm0, %xmm2            # + c
    movsd   %xmm2, (%r15,%rax,8)    # store to dest

    incq    %rax
    jmp     .Lkscalar

.Ldone_k:
    incq    %r9
    jmp     .Ljloop

.Ldone_j:
    incq    %r8
    jmp     .Liloop

.Ldone_i:
    # swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jne     .Lhalfstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
.Lcst:
    .double 0.125
