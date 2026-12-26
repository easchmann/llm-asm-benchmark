    .globl dot
    .type dot, @function

dot:
    mov     rax, rdi              ; rax = n
    vpxor   ymm0, ymm0, ymm0     ; acc0 = 0
    vpxor   ymm1, ymm1, ymm1     ; acc1 = 0
    vxorpd  xmm2, xmm2, xmm2     ; remainder acc = 0

    cmp     rax, 8
    jb      .Lremainder

.Lmain_loop:
    vmulpd  ymm3, ymmword [rsi], ymmword [rdx]
    vaddpd  ymm0, ymm0, ymm3
    vmulpd  ymm3, ymmword [rsi+32], ymmword [rdx+32]
    vaddpd  ymm1, ymm1, ymm3
    add     rsi, 64
    add     rdx, 64
    sub     rax, 8
    cmp     rax, 8
    jae     .Lmain_loop

.Lremainder:
    test    rax, rax
    je      .Lcombine
    cmp     rax, 2
    jb      .Lsingle

.Lrem_pairs:
    vmulpd  xmm3, xmmword [rsi], xmmword [rdx]
    vaddpd  xmm2, xmm2, xmm3
    add     rsi, 16
    add     rdx, 16
    sub     rax, 2
    cmp     rax, 2
    jae     .Lrem_pairs
    test    rax, rax
    je      .Lcombine

.Lsingle:
    vmulsd  xmm3, xmmword [rsi], xmmword [rdx]
    vaddsd  xmm2, xmm2, xmm3

.Lcombine:
    ; Horizontal sum of ymm0
    movdqa  xmm4, ymm0
    vextractf128 $1, xmm5, ymm0
    vaddpd  xmm4, xmm4, xmm5

    ; Horizontal sum of ymm1
    movdqa  xmm5, ymm1
    vextractf128 $1, xmm6, ymm1
    vaddpd  xmm5, xmm5, xmm6

    ; Sum all partials
    vaddpd  xmm4, xmm4, xmm5
    vaddpd  xmm4, xmm4, xmm2

    ; Final scalar reduction
    movhlps xmm4, xmm5
    vaddsd  xmm0, xmm4, xmm5

    ret
