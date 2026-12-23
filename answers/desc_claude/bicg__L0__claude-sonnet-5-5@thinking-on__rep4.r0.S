        .text
        .globl bicg
        .type bicg, @function
bicg:
        push    %rbx
        mov     16(%rsp), %rax          # r pointer (7th arg)
        mov     %rdi, %rbx
        and     $-4, %rbx               # m rounded down to multiple of 4
        xor     %r10, %r10
        vxorpd  %xmm3, %xmm3, %xmm3
.Lzero:
        vmovsd  %xmm3, (%rcx,%r10,8)
        inc     %r10
        cmp     %rdi, %r10
        jb      .Lzero

        xor     %r11, %r11
.Louter:
        vbroadcastsd (%rax,%r11,8), %ymm0
        vxorpd  %ymm2, %ymm2, %ymm2
        xor     %r10, %r10
.Lvec:
        cmp     %rbx, %r10
        jae     .Lreduce
        vmovupd (%rdx,%r10,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm4
        vaddpd  (%rcx,%r10,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%r10,8)
        vmulpd  (%r9,%r10,8), %ymm1, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        add     $4, %r10
        jmp     .Lvec
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
.Ltail:
        cmp     %rdi, %r10
        jae     .Ldone
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm4
        vaddsd  (%rcx,%r10,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%r10,8)
        vmulsd  (%r9,%r10,8), %xmm1, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        inc     %r10
        jmp     .Ltail
.Ldone:
        vmovsd  %xmm2, (%r8,%r11,8)
        lea     (%rdx,%rdi,8), %rdx
        inc     %r11
        cmp     %rsi, %r11
        jb      .Louter

        vzeroupper
        pop     %rbx
        ret
        .size bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
