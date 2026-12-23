        .text
        .globl  heat3d
        .type   heat3d, @function

.macro PASS src, dst
        lea     (\src,%r11), %r12
        add     %r10, %r12
        lea     (\dst,%r11), %r13
        add     %r10, %r13
        mov     8(%rsp), %r14
        sub     $1, %r14
1:
        mov     %r12, %rbx
        mov     %r13, %rbp
        mov     8(%rsp), %r15
        sub     $1, %r15
2:
        lea     (%rbx,%r10), %r8
        mov     %rbx, %r9
        sub     %r10, %r9
        lea     (%rbx,%r11), %rdi
        mov     %rbx, %rsi
        sub     %r11, %rsi
        mov     $1, %eax
3:
        cmp     16(%rsp), %rax
        jg      4f
        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm4
        vmovupd (%rdi,%rax,8), %ymm1
        vaddpd  (%rsi,%rax,8), %ymm1, %ymm1
        vsubpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd (%r8,%rax,8), %ymm2
        vaddpd  (%r9,%rax,8), %ymm2, %ymm2
        vsubpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd 8(%rbx,%rax,8), %ymm3
        vaddpd  -8(%rbx,%rax,8), %ymm3, %ymm3
        vsubpd  %ymm4, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rbp,%rax,8)
        add     $4, %rax
        jmp     3b
4:
        cmp     8(%rsp), %rax
        jge     5f
        vmovsd  (%rbx,%rax,8), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm4
        vmovsd  (%rdi,%rax,8), %xmm1
        vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
        vsubsd  %xmm4, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  (%r8,%rax,8), %xmm2
        vaddsd  (%r9,%rax,8), %xmm2, %xmm2
        vsubsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  8(%rbx,%rax,8), %xmm3
        vaddsd  -8(%rbx,%rax,8), %xmm3, %xmm3
        vsubsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbp,%rax,8)
        add     $1, %rax
        jmp     4b
5:
        add     %r10, %rbx
        add     %r10, %rbp
        sub     $1, %r15
        jnz     2b
        add     %r11, %r12
        add     %r11, %r13
        sub     $1, %r14
        jnz     1b
.endm

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $24, %rsp
        mov     %rdi, 0(%rsp)
        lea     -1(%rsi), %rax
        mov     %rax, 8(%rsp)
        lea     -5(%rsi), %rax
        mov     %rax, 16(%rsp)
        lea     (,%rsi,8), %r10
        mov     %rsi, %r11
        imul    %rsi, %r11
        shl     $3, %r11
        vbroadcastsd .Lc_eighth(%rip), %ymm15
        vbroadcastsd .Lc_two(%rip), %ymm14
.Lstep:
        PASS    %rdx, %rcx
        PASS    %rcx, %rdx
        subq    $1, 0(%rsp)
        jnz     .Lstep
        vzeroupper
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.Lc_eighth:
        .double 0.125
.Lc_two:
        .double 2.0

        .section .note.GNU-stack,"",@progbits
