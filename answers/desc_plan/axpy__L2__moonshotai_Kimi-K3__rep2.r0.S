    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd  %xmm0, %ymm0      @ ymm0 = {a, a, a, a}; xmm0 low lane still = a
    movq    %rdi, %rcx              @ rcx = n (live countdown)

.Lvec_top:
    cmpq    $4, %rcx
    jb      .Ltail_check            @ fewer than 4 elements left -> scalar tail

    vmovupd (%rsi), %ymm1           @ xmm1.. = x[i..i+3]
    vmovupd (%rdx), %ymm2           @ ymm2 = y[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     @ ymm1 = a * x[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1     @ ymm1 = a * x[i..i+3] + y[i..i+3]
    vmovupd %ymm1, (%rdx)           @ store y[i..i+3]

    addq    $32, %rsi               @ advance x by 4 doubles
    addq    $32, %rdx               @ advance y by 4 doubles
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec_top

.Ltail_check:
    testq   %rcx, %rcx
    jz      .Ldone

.Ltail_top:
    movsd   (%rsi), %xmm1           @ xmm1 = x[i]
    mulsd   %xmm0, %xmm1            @ xmm1 (low) = a * x[i]
    addsd   (%rdx), %xmm1           @ xmm1 (low) = a * x[i] + y[i]
    movsd   %xmm1, (%rdx)           @ store y[i]

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_top

.Ldone:
    vzeroupper                      @ clear upper YMM state for the caller
    ret
    .size   axpy, .-axpy
