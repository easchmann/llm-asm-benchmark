    .text
    .globl heat3d
    .type  heat3d, @function

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rsi, %r15            # r15 = n
    movq    %rdi, %r11            # r11 = tsteps

    # r14 = 8*n*n
    movq    %r15, %r14
    imulq   %r14, %r14
    shlq    $3, %r14              # r14 = 8*n*n

    # Broadcast 0.125 to ymm15
    movsd   .Lc0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Half-step count = 2 * tsteps
    shlq    $1, %r11              # r11 = 2*tsteps

.Lhalf:
    testq   %r11, %r11
    jz      .Lend

    # src = rdx, dst = rcx
    # i loop: i = 1 .. n-2
    movq    $1, %r9               # r9 = i
    movq    %r15, %r12
    subq    $2, %r12              # r12 = n-2

.Li:
    cmpq    %r9, %r12
    jg      .Lnext_half

    # j loop: j = 1 .. n-2
    movq    $1, %r10              # r10 = j
.Lj:
    cmpq    %r10, %r12
    jg      .Lnext_i

    # Compute line offset: 8*(i*n + j)*n
    movq    %r15, %rax
    imulq   %r9, %rax             # rax = i*n
    addq    %r10, %rax            # rax = i*n + j
    imulq   %r15, %rax            # rax = (i*n+j)*n
    shlq    $3, %rax              # rax = 8*(i*n+j)*n

    # src line base
    leaq    (%rdx, %rax), %r13    # r13 = &src[i,j,0]
    # dst line base
    leaq    (%rcx, %rax), %r8     # r8 = &dst[i,j,0]

    # 8*n
    movq    %r15, %rbp
    shlq    $3, %rbp              # rbp = 8*n

    # Neighbor line bases:
    # i-1: r13 - r14
    # i+1: r13 + r14
    # j-1: r13 - rbp
    # j+1: r13 + rbp

    # k loop: k = 1 .. n-2
    # Vector: 4 doubles at a time, then scalar for remainder.

    movq    $1, %r11              # r11 = k (reusing r11, was half-step count)
    # Recompute n-2
    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2

    # Vector part: while k+3 <= n-2, i.e., k <= n-5
.Lvec:
    cmpq    %r11, %rax
    jg      .Lscal

    # Check if k+3 <= n-2
    leaq    (%r11, $3), %rbx
    cmpq    %rbx, %rax
    jg      .Lscal

    # 8*k
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # Load 7 values (center + 6 neighbors), 4 doubles each
    # center
    vmovupd (%r13, %rax), %ymm0
    # i-1: r13 + 8*k - 8*n*n
    leaq    (%r13, %rax), %rbx
    subq    %r14, %rbx
    vmovupd (%rbx), %ymm1
    # i+1: r13 + 8*k + 8*n*n
    leaq    (%r13, %rax), %rbx
    addq    %r14, %rbx
    vmovupd (%rbx), %ymm2
    # j-1: r13 + 8*k - 8*n
    leaq    (%r13, %rax), %rbx
    subq    %rbp, %rbx
    vmovupd (%rbx), %ymm3
    # j+1: r13 + 8*k + 8*n
    leaq    (%r13, %rax), %rbx
    addq    %rbp, %rbx
    vmovupd (%rbx), %ymm4
    # k-1: r13 + 8*k - 8
    leaq    (%r13, %rax), %rbx
    subq    $8, %rbx
    vmovupd (%rbx), %ymm5
    # k+1: r13 + 8*k + 8
    leaq    (%r13, %rax), %rbx
    addq    $8, %rbx
    vmovupd (%rbx), %ymm6

    # Compute the six neighbor sums:
    # d_i = (i-1) - 2*center + (i+1) = (i-1 + i+1) - 2*center
    # d_j = (j-1 + j+1) - 2*center
    # d_k = (k-1 + k+1) - 2*center
    # result = center + 0.125*(d_i + d_j + d_k)
    #        = center + 0.125*((i-1 + i+1 + j-1 + j+1 + k-1 + k+1) - 6*center)
    #        = center + 0.125*(sum6 - 6*center)
    #        = center - 0.75*center + 0.125*sum6
    #        = 0.25*center + 0.125*sum6

    vaddpd  %ymm1, %ymm2, %ymm7   # ymm7 = (i-1) + (i+1)
    vaddpd  %ymm3, %ymm4, %ymm8   # ymm8 = (j-1) + (j+1)
    vaddpd  %ymm5, %ymm6, %ymm9   # ymm9 = (k-1) + (k+1)
    vaddpd  %ymm7, %ymm8, %ymm7   # ymm7 = (i-1 + i+1 + j-1 + j+1)
    vaddpd  %ymm9, %ymm7, %ymm7   # ymm7 = sum6

    vaddpd  %ymm0, %ymm0, %ymm10  # ymm10 = 2*center
    vaddpd  %ymm10, %ymm10, %ymm10 # ymm10 = 4*center (temporary, not needed)
    # Actually let me just do:
    # 6*center = 2*center + 4*center, but simpler:
    vaddpd  %ymm0, %ymm0, %ymm10  # ymm10 = 2*center (redo)
    vaddpd  %ymm10, %ymm0, %ymm10 # ymm10 = 3*center
    vaddpd  %ymm10, %ymm0, %ymm10 # ymm10 = 4*center
    vaddpd  %ymm10, %ymm0, %ymm10 # ymm10 = 5*center
    vaddpd  %ymm10, %ymm0, %ymm10 # ymm10 = 6*center

    vsubpd  %ymm10, %ymm7, %ymm7  # ymm7 = sum6 - 6*center
    vmulpd  %ymm15, %ymm7, %ymm7  # ymm7 = 0.125 * (sum6 - 6*center)
    vaddpd  %ymm0, %ymm7, %ymm7   # ymm7 = center + 0.125*(sum6 - 6*center)

    # Store to dst
    vmovupd %ymm7, (%r8, %rax)

    # k += 4
    addq    $4, %r11
    jmp     .Lvec

.Lscal:
    # Scalar: k from r11 to n-2 (rax = n-2)
    cmpq    %r11, %rax
    jg      .Lnext_j

    # 8*k
    movq    %r11, %rax
    shlq    $3, %rax

    # Load 7 scalar values
    movupd  (%r13, %rax), %xmm0       # center
    leaq    (%r13, %rax), %rbx
    subq    %r14, %rbx
    movupd  (%rbx), %xmm1             # i-1
    leaq    (%r13, %rax), %rbx
    addq    %r14, %rbx
    movupd  (%rbx), %xmm2             # i+1
    leaq    (%r13, %rax), %rbx
    subq    %rbp, %rbx
    movupd  (%rbx), %xmm3             # j-1
    leaq    (%r13, %rax), %rbx
    addq    %rbp, %rbx
    movupd  (%rbx), %xmm4             # j+1
    leaq    (%r13, %rax), %rbx
    subq    $8, %rbx
    movupd  (%rbx), %xmm5             # k-1
    leaq    (%r13, %rax), %rbx
    addq    $8, %rbx
    movupd  (%rbx), %xmm6             # k+1

    # Compute sum6 - 6*center
    addpd   %xmm1, %xmm2              # xmm2 = (i-1) + (i+1)
    addpd   %xmm3, %xmm4              # xmm4 = (j-1) + (j+1)
    addpd   %xmm5, %xmm6              # xmm6 = (k-1) + (k+1)
    addpd   %xmm2, %xmm4              # xmm4 = (i-1 + i+1 + j-1 + j+1)
    addpd   %xmm6, %xmm4              # xmm4 = sum6

    addpd   %xmm0, %xmm0, %xmm7       # xmm7 = 2*center
    addpd   %xmm7, %xmm0, %xmm7       # xmm7 = 3*center
    addpd   %xmm7, %xmm0, %xmm7       # xmm7 = 4*center
    addpd   %xmm7, %xmm0, %xmm7       # xmm7 = 5*center
    addpd   %xmm7, %xmm0, %xmm7       # xmm7 = 6*center

    subpd   %xmm7, %xmm4, %xmm4       # xmm4 = sum6 - 6*center
    mulpd   .Lc0125(%rip), %xmm4      # xmm4 = 0.125 * (sum6 - 6*center)
    addpd   %xmm0, %xmm4, %xmm4       # xmm4 = center + 0.125*(sum6 - 6*center)

    # Store
    movupd  %xmm4, (%r8, %rax)

    addq    $1, %r11
    jmp     .Lscal

.Lnext_j:
    addq    $1, %r10
    jmp     .Lj

.Lnext_i:
    addq    $1, %r9
    jmp     .Li

.Lnext_half:
    # Swap src and dst
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx
    decq    %r11
    jmp     .Lhalf

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
