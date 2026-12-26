    .text
    .globl mvt
    .type mvt, @function
# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
mvt:
    test    %rdi, %rdi
    jle     .Ldone
    push    %rbx
    mov     %rdi, %r11
    and     $-4, %r11              # n rounded down to a multiple of 4
    mov     %r9, %rax              # row pointer
    xor     %ebx, %ebx             # i

.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r10d, %r10d
.Lv1:
    cmp     %r11, %r10
    jae     .Lt1
    vmovupd (%rax,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r10
    jmp     .Lv1
.Lt1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ls1:
    cmp     %rdi, %r10
    jae     .Lst1
    vmovsd  (%rax,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r10
    jmp     .Ls1
.Lst1:
    vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rbx,8)
    lea     (%rax,%rdi,8), %rax
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lrow1

    # part 2
    mov     %r9, %rax
    xor     %ebx, %ebx
.Lrow2:
    vbroadcastsd (%r8,%rbx,8), %ymm2
    xor     %r10d, %r10d
.Lv2:
    cmp     %r11, %r10
    jae     .Ls2
    vmulpd  (%rax,%r10,8), %ymm2, %ymm1
    vaddpd  (%rdx,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r10,8)
    add     $4, %r10
    jmp     .Lv2
.Ls2:
    cmp     %rdi, %r10
    jae     .Lnext2
    vmovsd  (%rax,%r10,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r10,8)
    inc     %r10
    jmp     .Ls2
.Lnext2:
    lea     (%rax,%rdi,8), %rax
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lrow2

    vzeroupper
    pop     %rbx
.Ldone:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
