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

    # r14 = 8*n*n
    movq    %r15, %r14
    imulq   %r14, %r14
    shlq    $3, %r14              # r14 = 8*n*n

    # 8*n in r12
    movq    %r15, %r12
    shlq    $3, %r12              # r12 = 8*n

    # Broadcast 0.125 to ymm15
    vmovsd  .Lc0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Half-step count = 2 * tsteps
    movq    %rdi, %r11
    shlq    $1, %r11              # r11 = 2*tsteps

.Lhalf:
    testq   %r11, %r11
    jz      .Lend

    # src = rdx, dst = rcx
    # i loop: i = 1 .. n-2
    movq    $1, %r9               # r9 = i
    movq    %r15, %r8
    subq    $2, %r8               # r8 = n-2

.Li:
    cmpq    %r9, %r8
    jg      .Lnext_half

    # j loop: j = 1 .. n-2
    movq    $1, %r10              # r10 = j
.Lj:
    cmpq    %r10, %r8
    jg      .Lnext_i

    # Compute line offset: 8*(i*n + j)*n
    movq    %r15, %rax
    imulq   %r9, %rax             # rax = i*n
    addq    %r10, %rax            # rax = i*n + j
    imulq   %r15, %rax            # rax = (i*n+j)*n
    shlq    $3, %rax              # rax = 8*(i*n+j)*n

    # src line base: &src[i,j,0]
    leaq    (%rdx, %rax), %r13    # r13 = src line base
    # dst line base: &dst[i,j,0]
    leaq    (%rcx, %rax), %rbp    # rbp = dst line base

    # k loop: k = 1 .. n-2
    movq    $1, %r11              # r11 = k
    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2

    # Determine end of vector part: 1 + ((n-2) & -4)
    # ((n-2) & -4) = ((n-2) >> 2) << 2
    # Then end_k = 1 + ((n-2) & -4)
    # Vector part: k from 1 while k < end_k, step 4
    # So k_max_vec = end_k - 1
    # Let's compute: tmp = n-2, aligned = tmp & ~3 = tmp - (tmp & 3)
    movq    %r15, %rbx
    subq    $2, %rbx              # rbx = n-2
    movq    %rbx, %r14
    andq    $3, %r14
    subq    %r14, %rbx            # rbx = (n-2) & ~3
    addq    $1, %rbx              # rbx = 1 + (n-2) & ~3 = end_k
    # Vector loop: k from 1, step 4, while k < rbx
    # Actually the plan says: k from 1 while k < r11, step 4, where r11 = 1 + ((n-2) & -4)
    # But wait, ((n-2) & -4) is the largest multiple of 4 <= n-2.
    # So r11 = 1 + (n-2 & -4). This is the first k where we can't fit 4 elements starting at k.
    # Let me re-read: "r11 the end of the vector part over k, 1 + ((n - 2) & -4)"
    # Vector part: k from 1 while k < r11, step 4.
    # So the last k in vector part is r11 - 4 (if r11 - 1 >= 1 and r11 - 4 >= 1).

.Lvec:
    cmpq    %r11, %rbx
    jge     .Lscal

    # 8*k
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # base pointer for current k in src
    leaq    (%r13, %rax), %r12    # r12 = &src[i,j,k]

    # Load center
    vmovupd (%r12), %ymm0

    # i-1: offset -8*n*n
    leaq    (%r12, -%r14), %rbx
    vmovupd (%rbx), %ymm1

    # i+1: offset +8*n*n
    leaq    (%r12, %r14), %rbx
    vmovupd (%rbx), %ymm2

    # j-1: offset -8*n
    leaq    (%r12, -%r12), %rbx
    vmovupd (%rbx), %ymm3

    # j+1: offset +8*n
    leaq    (%r12, %r12), %rbx
    vmovupd (%rbx), %ymm4

    # k-1: offset -8
    vmovupd -8(%r12), %ymm5

    # k+1: offset +8
    vmovupd 8(%r12), %ymm6

    # d_i = ymm2 - 2*ymm0 + ymm1
    vaddpd  %ymm0, %ymm0, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vsubpd  %ymm1, %ymm7, %ymm7   # ymm7 = ymm1 + ymm2 + ymm0... wait
    # Let me redo: d_i = (i+1) - 2*center + (i-1) = ymm2 - 2*ymm0 + ymm1
    vsubpd  %ymm0, %ymm2, %ymm7   # ymm7 = ymm2 - ymm0
    vsubpd  %ymm0, %ymm7, %ymm7   # ymm7 = ymm2 - 2*ymm0
    vaddpd  %ymm1, %ymm7, %ymm7   # ymm7 = ymm2 - 2*ymm0 + ymm1 = d_i

    # d_j = ymm4 - 2*ymm0 + ymm3
    vsubpd  %ymm0, %ymm4, %ymm8   # ymm8 = ymm4 - ymm0
    vsubpd  %ymm0, %ymm8, %ymm8   # ymm8 = ymm4 - 2*ymm0
    vaddpd  %ymm3, %ymm8, %ymm8   # ymm8 = d_j

    # d_k = ymm6 - 2*ymm0 + ymm5
    vsubpd  %ymm0, %ymm6, %ymm9   # ymm9 = ymm6 - ymm0
    vsubpd  %ymm0, %ymm9, %ymm9   # ymm9 = ymm6 - 2*ymm0
    vaddpd  %ymm5, %ymm9, %ymm9   # ymm9 = d_k

    # result = center + 0.125*(d_i + d_j + d_k)
    vaddpd  %ymm7, %ymm8, %ymm10  # ymm10 = d_i + d_j
    vaddpd  %ymm9, %ymm10, %ymm10 # ymm10 = d_i + d_j + d_k
    vmulpd  %ymm15, %ymm10, %ymm10 # ymm10 = 0.125 * (d_i + d_j + d_k)
    vaddpd  %ymm0, %ymm10, %ymm10 # ymm10 = center + 0.125*(...) = result

    # Store to dst
    leaq    (%rbp, %rax), %r12    # r12 = &dst[i,j,k]
    vmovupd %ymm10, (%r12)

    # Advance k by 4
    addq    $4, %r11
    jmp     .Lvec

.Lscal:
    cmpq    %r11, %rax
    jg      .Lnext_j

    # Scalar: k = r11 .. n-2 (rax = n-2)
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # base pointer for current k in src
    leaq    (%r13, %rax), %r12    # r12 = &src[i,j,k]

    # Load center and neighbors (scalar)
    movsd   (%r12), %xmm0         # center

    # i-1
    leaq    (%r12, -%r14), %rbx
    movsd   (%rbx), %xmm1

    # i+1
    leaq    (%r12, %r14), %rbx
    movsd   (%rbx), %xmm2

    # j-1
    leaq    (%r12, -%r12), %rbx
    movsd   (%rbx), %xmm3

    # j+1
    leaq    (%r12, %r12), %rbx
    movsd   (%rbx), %xmm4

    # k-1
    movsd   -8(%r12), %xmm5

    # k+1
    movsd   8(%r12), %xmm6

    # d_i = (i+1) - 2*center + (i-1)
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2          # xmm2 = i-1 + i+1 + center... wait
    # Let me redo: d_i = ymm2 - 2*center + ymm1 in scalar
    movsd   %xmm2, %xmm7
    subsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7          # xmm7 = d_i

    # d_j
    movsd   %xmm4, %xmm8
    subsd   %xmm0, %xmm8
    subsd   %xmm0, %xmm8
    addsd   %xmm3, %xmm8          # xmm8 = d_j

    # d_k
    movsd   %xmm6, %xmm9
    subsd   %xmm0, %xmm9
    subsd   %xmm0, %xmm9
    addsd   %xmm5, %xmm9          # xmm9 = d_k

    # result = center + 0.125*(d_i + d_j + d_k)
    addsd   %xmm7, %xmm8
    addsd   %xmm9, %xmm8
    mulsd   .Lc0125(%rip), %xmm8
    addsd   %xmm0, %xmm8

    # Store to dst
    leaq    (%rbp, %rax), %r12
    movsd   %xmm8, (%r12)

    # Advance k by 1
    addq    $1, %r11
    jmp     .Lscal

.Lnext_j:
    addq    $1, %r10
    jmp     .Lj

.Lnext_i:
    addq    $1, %r9
    jmp     .Li

.Lnext_half:
    # Swap rdx and rcx
    xchgq   %rdx, %rcx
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
