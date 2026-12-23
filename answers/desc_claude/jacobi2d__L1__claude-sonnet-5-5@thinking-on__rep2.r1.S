    .text
    .globl jacobi2d
    .type jacobi2d, @function

# sweep(src=%r8, dst=%r9) ; uses r10 row cnt, r11 col idx, rax/rbx ptrs
# rsi = n, r13 = row bytes
.macro SWEEP src, dst, id
    lea     (\src,%r13), %rax        # src row 1
    lea     (\dst,%r13), %rbx        # dst row 1
    lea     -2(%rsi), %r10           # rows remaining
.Lrow\id:
    mov     $1, %r11                 # column index j
    lea     -1(%rsi), %r12           # n-1 (limit)
.Lvec\id:
    lea     4(%r11), %r14
    cmp     %r12, %r14               # j+4 <= n-1 ?
    jg      .Ltail\id
    vmovupd (%rax,%r11,8), %ymm1
    vaddpd  -8(%rax,%r11,8), %ymm1, %ymm1
    vaddpd  8(%rax,%r11,8), %ymm1, %ymm1
    mov     %rax, %r15
    add     %r13, %r15
    vaddpd  (%r15,%r11,8), %ymm1, %ymm1
    mov     %rax, %r15
    sub     %r13, %r15
    vaddpd  (%r15,%r11,8), %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%r11,8)
    add     $4, %r11
    jmp     .Lvec\id
.Ltail\id:
    cmp     %r12, %r11
    jge     .Lnext\id
    vmovsd  (%rax,%r11,8), %xmm1
    vaddsd  -8(%rax,%r11,8), %xmm1, %xmm1
    vaddsd  8(%rax,%r11,8), %xmm1, %xmm1
    mov     %rax, %r15
    add     %r13, %r15
    vaddsd  (%r15,%r11,8), %xmm1, %xmm1
    mov     %rax, %r15
    sub     %r13, %r15
    vaddsd  (%r15,%r11,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%r11,8)
    inc     %r11
    jmp     .Ltail\id
.Lnext\id:
    add     %r13, %rax
    add     %r13, %rbx
    dec     %r10
    jnz     .Lrow\id
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsi, %r13
    shl     $3, %r13                 # row stride in bytes
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0
.Lstep:
    SWEEP %rdx, %rcx, a
    SWEEP %rcx, %rdx, b
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
