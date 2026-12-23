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

    # rdi = 2 * tsteps
    addq    %rdi, %rdi

    # rbx = n
    movq    %rsi, %rbx

    # rbp = 8 * n * n (bytes per i-plane)
    movq    %rbx, %rsi
    imulq   %rsi, %rsi          # n*n
    shlq    $3, %rsi            # 8*n*n
    movq    %rsi, %rbp

    # r13 = 8 * n (bytes per j-line)
    movq    %rbx, %r13
    shlq    $3, %r13

    # r11 = 1 + ((n-2) & -4)   # vector limit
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

    # Compute offset = ((i*n + j)*n)*8
    movq    %r8, %rax
    imulq   %rbx, %rax          # i*n
    addq    %r9, %rax           # + j
    imulq   %rbx, %rax          # * n
    shlq    $3, %rax            # * 8

    # r14 = source line (i,j,0)
    # r15 = dest line (i,j,0)
    leaq    (%rdx,%rax), %r14
    leaq    (%rcx,%rax), %r15

    # Line pointers:
    # r12 = i+1 plane
    # r10 = i-1 plane
    # rsi = j-1 plane
    # rdi = j+1 plane
    movq    %r14, %r12
    addq    %rbp, %r12          # + 8*n*n

    movq    %r14, %r10
    subq    %rbp, %r10          # - 8*n*n

    movq    %r14, %rsi
    subq    %r13, %rsi          # - 8*n

    movq    %r14, %rdi
    addq    %r13, %rdi          # + 8*n

    # Loop over k: 1 .. n-2
    movq    $1, %rax
.Lkloop:
    cmpq    %r11, %rax
    jge     .Lkscalar

    # Vector part: 4 elements
    vmovupd (%r14,%rax,8), %ymm0    # c
    vmovupd (%r10,%rax,8), %ymm1    # i-1
    vmovupd (%r12,%rax,8), %ymm2    # i+1
    vaddpd  %ymm1, %ymm2, %ymm1     # i-1 + i+1
    vaddpd  %ymm0, %ymm0, %ymm2     # 2c
    vsubpd  %ymm2, %ymm1, %ymm1     # d_i

    vmovupd (%rsi,%rax,8), %ymm2    # j-1
    vmovupd (%rdi,%rax,8), %ymm3    # j+1
    vaddpd  %ymm2, %ymm3, %ymm2     # j-1 + j+1
    vaddpd  %ymm0, %ymm0, %ymm3     # 2c
    vsubpd  %ymm3, %ymm2, %ymm2     # d_j

    vmovupd 8(%r14,%rax,8), %ymm3   # k+1
    vmovupd -8(%r14,%rax,8), %ymm4  # k-1
    vaddpd  %ymm3, %ymm4, %ymm3     # k+1 + k-1
    vaddpd  %ymm0, %ymm0, %ymm4     # 2c
    vsubpd  %ymm4, %ymm3, %ymm3     # d_k

    vmulpd  %ymm15, %ymm1, %ymm1    # 0.125*d_i
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125*d_j
    vmulpd  %ymm15, %ymm3, %ymm3    # 0.125*d_k
    vaddpd  %ymm0, %ymm1, %ymm0     # c + d_i*0.125
    vaddpd  %ymm0, %ymm2, %ymm0     # + d_j*0.125
    vaddpd  %ymm0, %ymm3, %ymm0     # + d_k*0.125
    vmovupd %ymm0, (%r15,%rax,8)

    addq    $4, %rax
    jmp     .Lkloop

.Lkscalar:
    cmpq    %rbx, %rax
    jge     .Ldone_k

    # scalar
    movsd   (%r14,%rax,8), %xmm0    # c

    # d_i
    movsd   (%r12,%rax,8), %xmm1
    addsd   (%r10,%rax,8), %xmm1
    movapd  %xmm0, %xmm2
    addsd   %xmm2, %xmm2            # 2c
    subsd   %xmm2, %xmm1            # d_i
    movsd   %xmm1, %xmm4

    # d_j
    movsd   (%rdi,%rax,8), %xmm1
    addsd   (%rsi,%rax,8), %xmm1
    movapd  %xmm0, %xmm2
    addsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm1            # d_j
    movsd   %xmm1, %xmm5

    # d_k
    movsd   8(%r14,%rax,8), %xmm1
    addsd   -8(%r14,%rax,8), %xmm1
    movapd  %xmm0, %xmm2
    addsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm1            # d_k

    addsd   %xmm4, %xmm1            # + d_i
    addsd   %xmm5, %xmm1            # + d_j
    mulsd   %xmm15, %xmm1           # * 0.125
    addsd   %xmm0, %xmm1            # + c
    movsd   %xmm1, (%r15,%rax,8)

    incq    %rax
    jmp     .Lkscalar

.Ldone_k:
    incq    %r9
    jmp     .Ljloop

.Ldone_j:
    incq    %r8
    jmp     .Liloop

.Ldone_i:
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
