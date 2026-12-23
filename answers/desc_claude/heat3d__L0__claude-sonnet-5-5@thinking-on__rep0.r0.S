    .text
    .globl heat3d
    .type heat3d, @function

.macro PASS src, dst
    lea  (\src,%r9), %rbx
    add  %r8, %rbx
    lea  (\dst,%r9), %rbp
    add  %r8, %rbp
    lea  -2(%r13), %r10          # i counter = n-2
.Li\@:
    lea  -2(%r13), %r11          # j counter = n-2
.Lj\@:
    lea  (%rbx,%r9), %rax        # i+1 row
    mov  %rbx, %r15
    sub  %r9, %r15               # i-1 row
    lea  (%rbx,%r8), %rsi        # j+1 row
    mov  %rbx, %rdi
    sub  %r8, %rdi               # j-1 row
    mov  $1, %r12
.Lkv\@:
    lea  4(%r12), %r14
    cmp  %r13, %r14
    jg   .Lks\@
    vmovupd (%rbx,%r12,8), %ymm0
    vaddpd %ymm0, %ymm0, %ymm1
    vmovupd (%rax,%r12,8), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%r15,%r12,8), %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd (%rsi,%r12,8), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%rdi,%r12,8), %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd 8(%rbx,%r12,8), %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%rbx,%r12,8), %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%r12,8)
    add  $4, %r12
    jmp  .Lkv\@
.Lks\@:
    cmp  %r13, %r12
    jge  .Lkd\@
    vmovsd (%rbx,%r12,8), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1
    vmovsd (%rax,%r12,8), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%r15,%r12,8), %xmm2, %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd (%rsi,%r12,8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%rdi,%r12,8), %xmm3, %xmm3
    vmulsd %xmm15, %xmm3, %xmm3
    vmovsd 8(%rbx,%r12,8), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%rbx,%r12,8), %xmm4, %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp,%r12,8)
    inc  %r12
    jmp  .Lks\@
.Lkd\@:
    add  %r8, %rbx
    add  %r8, %rbp
    dec  %r11
    jnz  .Lj\@
    add  %r8, %rbx               # skip to next plane, row j=1
    add  %r8, %rbx
    add  %r8, %rbp
    add  %r8, %rbp
    dec  %r10
    jnz  .Li\@
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov  $0x3fc0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    lea  -1(%rsi), %r13          # n-1
    lea  (,%rsi,8), %r8          # n*8
    mov  %r8, %r9
    imul %rsi, %r9               # n*n*8
    push %rdi                    # t counter on stack
.Ltloop:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    decq (%rsp)
    jnz  .Ltloop
    pop  %rdi
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size heat3d, .-heat3d
