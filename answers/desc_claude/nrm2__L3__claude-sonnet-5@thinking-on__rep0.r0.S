.globl nrm2
.type nrm2,@function
nrm2:
    xorq    %rax, %rax          # index counter, starts at 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4-way sum of squares)
    movq    %rdi, %rcx          # rcx = n
    movq    %rcx, %rdx
    shrq    $2, %rdx            # rdx = n / 4
    testq   %rdx, %rdx
    je      .L_tail_init

.L_vec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    decq    %rdx
    jne     .L_vec_loop

.L_tail_init:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0 low lane now holds partial sum of squares

.L_tail_loop:
    cmpq    %rcx, %rax
    jge     .L_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_tail_loop

.L_done:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret
