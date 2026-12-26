.code64
.text
.globl trmv
.type trmv, @function
.size trmv, . - trmv

trmv:
    push    %r12
    mov     %rdi, %r8          # r8 = n
    mov     %rdx, %r9          # r9 = x
    test    %r8, %r8
    jle     .Ldone

    xor     %r10, %r10         # r10 = i (row index)

.Lrow:
    mov     %r10, %rax
    imul    %r8, %rax
    lea     (%rsi, %rax, 8), %r11   # r11 = &L[i*n]
    mov     %r9, %rax              # rax = x

    lea     (%r10, $1), %r12
    shr     $3, %r12              # r12 = (i+1) / 8

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %xmm3, %xmm3, %xmm3

    test    %r12, %r12
    jz      .Lrem

.Lvec:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, (%r11), %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    vmovupd 32(%rax), %ymm2
    vmulpd  %ymm2, 32(%r11), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    add     $64, %r11
    add     $64, %rax
    dec     %r12
    jnz     .Lvec

.Lrem:
    lea     (%r10, $1), %r12
    and     $7, %r12              # r12 = (i+1) % 8
    test    %r12, %r12
    jz      .Lhsum

    cmp     $4, %r12
    jb      .Lscalar
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, (%r11), %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    add     $32, %r11
    add     $32, %rax
    sub     $4, %r12

.Lscalar:
    test    %r12, %r12
    jz      .Lhsum
.Ltail:
    movsd   (%rax), %xmm2
    mulsd   (%r11), %xmm2
    vaddsd  %xmm3, %xmm2, %xmm3
    add     $8, %r11
    add     $8, %rax
    dec     %r12
    jnz     .Ltail

.Lhsum:
    vaddpd  %ymm0, %ymm1, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    movhlps %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm0
    movsd   %xmm0, (%rcx, %r10, 8)

    inc     %r10
    cmp     %r10, %r8
    jl      .Lrow

.Ldone:
    pop     %r12
    ret
