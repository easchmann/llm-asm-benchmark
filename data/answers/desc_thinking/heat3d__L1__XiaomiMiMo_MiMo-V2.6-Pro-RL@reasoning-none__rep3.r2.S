    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rsi, %rbp          # rbp = n
    movq    %rdx, %rbx          # rbx = current src (starts as A)
    movq    %rcx, %r15          # r15 = current dst (starts as B)

    testq   %rdi, %rdi
    jz      .Ldone
    movq    %rdi, %r14          # r14 = tsteps counter

    # Build constant 0.125 in ymm10
    movabs  $0x3FC0000000000000, %r8
    movq    %r8, %xmm0
    vbroadcastsd %xmm0, %ymm10

    # Precompute strides in bytes
    movq    %rbp, %r8
    imulq   %rbp, %r8
    imulq   $8, %r8             # r8 = n*n*8 = i-stride
    movq    %rbp, %r9
    imulq   $8, %r9             # r9 = n*8 = j-stride

.Lstep_all:
    movq    $1, %r12            # i = 1
.Li_all:
    movq    $1, %r13            # j = 1
.Lj_all:
    # Compute byte offset of (i, j, 1):
    #   ((i*n + j)*n + 1) * 8
    movq    %r12, %rax
    imulq   %rbp, %rax          # i*n
    addq    %r13, %rax          # i*n+j
    imulq   %rbp, %rax          # (i*n+j)*n
    leaq    1(%rax), %rax       # +1
    shlq    $3, %rax            # *8 bytes

    leaq    (%rbx, %rax), %rsi  # src ptr to k=1
    leaq    (%r15, %rax), %rdi  # dst ptr to k=1

    movq    %rbp, %r10
    subq    $2, %r10            # r10 = n-2 interior k's to process

    # Four-wide vector loop
    movq    %r10, %r11
    shrq    $2, %r11
    jz      .Ltail

.Lvec:
    # Load center and 6 neighbors as 4 doubles each
    vmovupd (%rsi),        %ymm0    # A
    vmovupd 8(%rsi),       %ymm1    # A k+1
    vmovupd -8(%rsi),      %ymm2    # A k-1
    movq    %rsi, %rdx
    addq    %r9, %rdx
    vmovupd (%rdx),        %ymm3    # A j+1
    movq    %rsi, %rdx
    subq    %r9, %rdx
    vmovupd (%rdx),        %ymm4    # A j-1
    movq    %rsi, %rdx
    addq    %r8, %rdx
    vmovupd (%rdx),        %ymm5    # A i+1
    movq    %rsi, %rdx
    subq    %r8, %rdx
    vmovupd (%rdx),        %ymm6    # A i-1

    # result = 0.125 * (2*A + sum_of_6_neighbors)
    vmovapd %ymm0, %ymm7
    vaddpd  %ymm7, %ymm7, %ymm7    # 2*A
    vaddpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm10, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r11
    jnz     .Lvec

.Ltail:
    movq    %r10, %r11
    andq    $3, %r11
    jz      .Lkend

.Lscalar:
    movsd   (%rsi),        %xmm0   # A
    movsd   8(%rsi),       %xmm1   # k+1
    movsd   -8(%rsi),      %xmm2   # k-1
    movq    %rsi, %rdx
    addq    %r9, %rdx
    movsd   (%rdx),        %xmm3   # j+1
    movq    %rsi, %rdx
    subq    %r9, %rdx
    movsd   (%rdx),        %xmm4   # j-1
    movq    %rsi, %rdx
    addq    %r8, %rdx
    movsd   (%rdx),        %xmm5   # i+1
    movq    %rsi, %rdx
    subq    %r8, %rdx
    movsd   (%rdx),        %xmm6   # i-1

    movapd  %xmm0, %xmm7
    addsd   %xmm7, %xmm7           # 2*A
    addsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r11
    jnz     .Lscalar

.Lkend:
    # j++ ; j < n-1  (so j runs 1..n-2)
    incq    %r13
    movq    %rbp, %rax
    subq    $1, %rax                # rax = n-1
    cmpq    %rax, %r13
    jl      .Lj_all

    # i++ ; i < n-1  (so i runs 1..n-2)
    incq    %r12
    cmpq    %rax, %r12
    jl      .Li_all

    # Swap src and dst
    movq    %rbx, %rax
    movq    %r15, %rbx
    movq    %rax, %r15

    decq    %r14
    jnz     .Lstep_all

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
