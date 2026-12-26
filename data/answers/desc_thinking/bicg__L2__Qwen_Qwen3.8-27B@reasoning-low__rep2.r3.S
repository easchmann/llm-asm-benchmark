    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A (row pointer, advances)
    movq    %rcx, %rbx          # rbx = s
    movq    %r8,  %r15          # r15 = q
    movq    %r9,  %r10          # r10 = p
    movq    8(%rbp), %r11      # r11 = r (7th arg, first on stack)

    movq    %r12, %r8
    salq    $3, %r8            # r8 = m * 8 (row stride in bytes)

    xorl    %eax, %eax         # i = 0

.outer_loop:
    cmpq    %r13, %rax
    jge     .done_outer

    movsd   (%r11, %rax, 8), %xmm0   # xmm0 = r[i]
    xorps   %xmm1, %xmm1            # q_acc = 0
    xorl    %ecx, %ecx              # j = 0

    cmpq    $4, %r12
    jl      .tail_only

    movq    %r12, %r9
    subq    $4, %r9                 # r9 = m - 4 (vec loop limit)

.vec_loop:
    vmovupd (%r14, %rcx, 8), %ymm2  # ymm2 = A_row[j..j+3]
    vmovupd (%r10, %rcx, 8), %ymm3  # ymm3 = p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm4     # ymm4 = A_row * p

    # Horizontal sum of ymm4 into xmm4 (low 64 bits)
    vextractf128 $1, %ymm4, %xmm5   # xmm5 = high 128 bits of ymm4
    vaddpd     %xmm5, %xmm4, %xmm4  # xmm4 = low + high
    vshufpd    $1, %xmm4, %xmm4, %xmm4  # swap lanes
    vaddpd     %xmm4, %xmm4, %xmm4  # sum the two doubles
    addsd      %xmm4, %xmm1         # q_acc += dot product chunk

    # s[j..j+3] += A_row[j..j+3] * r[i]
    vbroadcastsd %xmm0, %ymm6
    vmulpd       %ymm6, %ymm2, %ymm7
    vmovupd      (%rbx, %rcx, 8), %ymm5
    vaddpd       %ymm7, %ymm5, %ymm7
    vmovupd      %ymm7, (%rbx, %rcx, 8)

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jle     .vec_loop

.tail_only:
    movq    %r12, %r9
    subq    %rcx, %r9               # remaining = m - j
    jz      .store_q

.tail_loop:
    movsd   (%r14, %rcx, 8), %xmm2
    mulsd   (%r10, %rcx, 8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r14, %rcx, 8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%rbx, %rcx, 8), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%rbx, %rcx, 8)
    incq    %rcx
    decq    %r9
    jnz     .tail_loop

.store_q:
    movsd   %xmm1, (%r15, %rax, 8)  # q[i] = q_acc
    addq    %r8, %r14               # advance A row pointer
    incq    %rax
    jmp     .outer_loop

.done_outer:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
