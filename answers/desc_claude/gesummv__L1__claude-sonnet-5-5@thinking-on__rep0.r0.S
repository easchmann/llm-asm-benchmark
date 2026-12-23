    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    test    %rdi, %rdi
    jle     done
    mov     %rdi, %r11
    and     $-4, %r11
    xor     %r10d, %r10d
row:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax
    test    %r11, %r11
    je      reduce
vloop:
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    add     $4, %rax
    cmp     %r11, %rax
    jb      vloop
reduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
tail:
    cmp     %rdi, %rax
    jae     finish
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    inc     %rax
    jmp     tail
finish:
    vmovsd  %xmm2, (%rcx,%r10,8)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    mov     %rdi, %rax
    shl     $3, %rax
    add     %rax, %rsi
    add     %rax, %rdx
    inc     %r10
    cmp     %rdi, %r10
    jb      row
    vzeroupper
done:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
