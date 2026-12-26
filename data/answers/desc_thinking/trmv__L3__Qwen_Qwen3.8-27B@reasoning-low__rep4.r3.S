.text
.globl trmv
.type trmv, @function
.size trmv, . - trmv

trmv:
    # rdi=n, rsi=L, rdx=x, rcx=y
    mov     r8, rdi          # r8 = n
    mov     r9, rdx          # r9 = x
    test    r8, r8
    jle     .Ldone

    xor     r10, r10         # r10 = i (row index)

.Lrow:
    # r11 = &L[i*n]
    mov     rax, r10
    imul    rax, r8
    lea     r11, [rsi + rax*8]
    mov     rax, r9          # rax = &x[0]

    # full 8-element groups = (i+1) >> 3
    lea     r12, [r10 + 1]
    shr     r12, 3

    vpxor   ymm0, ymm0, ymm0
    vpxor   ymm1, ymm1, ymm1
    vpxor   xmm3, xmm3, xmm3

    test    r12, r12
    jz      .Lrem

.Lvec:
    vmovapd ymm2, (rax)
    vmulpd  ymm2, (r11), ymm2
    vaddpd  ymm0, ymm0, ymm2
    vmovapd ymm2, 32(rax)
    vmulpd  ymm2, 32(r11), ymm2
    vaddpd  ymm1, ymm1, ymm2
    add     r11, $64
    add     rax, $64
    dec     r12
    jnz     .Lvec

.Lrem:
    # remaining = (i+1) & 7
    lea     r12, [r10 + 1]
    and     r12, $7
    test    r12, r12
    jz      .Lhsum

    # handle 4-wide chunk when remainder >= 4
    cmp     r12, $4
    jb      .Lscalar
    vmovapd ymm2, (rax)
    vmulpd  ymm2, (r11), ymm2
    vaddpd  ymm0, ymm0, ymm2
    add     r11, $32
    add     rax, $32
    mov     r12, $3

.Lscalar:
    test    r12, r12
    jz      .Lhsum
.Ltail:
    movsd   xmm2, (rax)
    mulpd   xmm2, (r11)
    vaddpd  xmm3, xmm3, xmm2
    add     r11, $8
    add     rax, $8
    dec     r12
    jnz     .Ltail

.Lhsum:
    # ymm0 = [a0, a1, a2, a3], ymm1 = [a4, a5, a6, a7], xmm3 = tail
    vaddpd  ymm0, ymm0, ymm1    # xmm0 = [a0+a4, a1+a5, a2+a6, a3+a7]
    movhlps xmm2, xmm0           # xmm2 = [a2+a6, a3+a7]
    vaddpd  xmm0, xmm0, xmm2   # xmm0 = [a0+a2+a4+a6, a1+a3+a5+a7]
    movhlps xmm2, xmm0           # xmm2 = [a1+a3+a5+a7]
    vaddsd  xmm0, xmm0, xmm2   # xmm0[0] = total of 8
    vaddsd  xmm0, xmm0, xmm3   # add scalar tail
    movq    (rcx, r10*8), xmm0

    inc     r10
    cmp     r10, r8
    jl      .Lrow

.Ldone:
    ret
