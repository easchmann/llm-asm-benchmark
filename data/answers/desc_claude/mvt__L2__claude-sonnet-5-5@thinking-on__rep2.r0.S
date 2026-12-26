    .text
    .globl mvt
    .type mvt, @function
# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
mvt:
    mov     %r9, %r11              # row pointer
    lea     -3(%rdi), %r9          # vector loop limit (n-3)
    xor     %eax, %eax             # i = 0
.Lrow:
    vbroadcastsd (%r8,%rax,8), %ymm1
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r10d, %r10d           # j = 0
.Lv:
    cmp     %r9, %r10
    jge     .Lred
    vmovupd (%r11,%r10,8), %ymm2
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rdx,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r10,8)
    add     $4, %r10
    jmp     .Lv
.Lred:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lt:
    cmp     %rdi, %r10
    jge     .Ldone
    vmovsd  (%r11,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r10,8)
    inc     %r10
    jmp     .Lt
.Ldone:
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    lea     (%r11,%rdi,8), %r11
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lrow
    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
