    .text
    .globl mvt
    .type mvt, @function
mvt:
    xor     %eax, %eax              # i = 0
    mov     %rdi, %r11
    and     $-4, %r11               # vector limit
.Louter:
    cmp     %rdi, %rax
    jge     .Ldone
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar sum
    vxorpd  %xmm3, %xmm3, %xmm3     # vector sum
    vmovsd  (%r8,%rax,8), %xmm1     # y_2[i]
    vbroadcastsd %xmm1, %ymm2
    xor     %r10d, %r10d            # j = 0
.Lvec:
    cmp     %r11, %r10
    jge     .Ltail
    vmovupd (%r9,%r10,8), %ymm4
    vmulpd  (%rcx,%r10,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm6
    vaddpd  (%rdx,%r10,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%r10,8)
    add     $4, %r10
    jmp     .Lvec
.Ltail:
    cmp     %rdi, %r10
    jge     .Lred
    vmovsd  (%r9,%r10,8), %xmm4
    vmulsd  (%rcx,%r10,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm4, %xmm6
    vaddsd  (%rdx,%r10,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx,%r10,8)
    inc     %r10
    jmp     .Ltail
.Lred:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    mov     %rdi, %r10
    shl     $3, %r10
    add     %r10, %r9               # next row
    inc     %rax
    jmp     .Louter
.Ldone:
    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
