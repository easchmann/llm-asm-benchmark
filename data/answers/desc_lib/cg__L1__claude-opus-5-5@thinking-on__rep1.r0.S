        .text

        .macro STENCIL
        mov     16(%rsp), %r10
        mov     %r10, %r9
        neg     %r9
        lea     8(,%r14,8), %r11
        mov     %r11, %r8
        neg     %r8
        xor     %eax, %eax
.Li\@:
        xor     %ecx, %ecx
.Lj\@:
        xor     %edx, %edx
.Lk\@:
        movsd   (%rsi), %xmm0
        mulsd   %xmm15, %xmm0
        test    %rax, %rax
        jz      .Ls1\@
        subsd   (%rsi,%r9), %xmm0
.Ls1\@:
        cmp     %r12, %rax
        jae     .Ls2\@
        subsd   (%rsi,%r10), %xmm0
.Ls2\@:
        test    %rcx, %rcx
        jz      .Ls3\@
        subsd   (%rsi,%r8), %xmm0
.Ls3\@:
        cmp     %r13, %rcx
        jae     .Ls4\@
        subsd   (%rsi,%r11), %xmm0
.Ls4\@:
        test    %rdx, %rdx
        jz      .Ls5\@
        subsd   -8(%rsi), %xmm0
.Ls5\@:
        cmp     %r14, %rdx
        jae     .Ls6\@
        subsd   8(%rsi), %xmm0
.Ls6\@:
        movsd   %xmm0, (%rdi)
        add     $8, %rsi
        add     $8, %rdi
        inc     %rdx
        cmp     %r14, %rdx
        jbe     .Lk\@
        inc     %rcx
        cmp     %r13, %rcx
        jbe     .Lj\@
        inc     %rax
        cmp     %r12, %rax
        jbe     .Li\@
        .endm

        .globl  cg
        .type   cg, @function
cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        mov     56(%rsp), %rax
        sub     $24, %rsp
        mov     %rax, 8(%rsp)

        mov     %rcx, %r15
        mov     %r8, %rbx
        mov     %r9, %rbp

        mov     %rdi, %rax
        imul    %rsi, %rax
        imul    %rdx, %rax
        mov     %rax, 0(%rsp)
        mov     %rsi, %rax
        imul    %rdx, %rax
        shl     $3, %rax
        mov     %rax, 16(%rsp)

        lea     -1(%rdi), %r12
        lea     -1(%rsi), %r13
        lea     -1(%rdx), %r14

        movabs  $0x4018000000000000, %rax
        movq    %rax, %xmm15

        mov     %rbp, %rsi
        mov     8(%rsp), %rdi
        STENCIL

        mov     8(%rsp), %rdi
        mov     0(%rsp), %rcx
        lea     (%rdi,%rcx,8), %rsi
        xorpd   %xmm14, %xmm14
        xor     %eax, %eax
.Linit:
        movsd   (%rbx,%rax,8), %xmm0
        subsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   %xmm0, (%rsi,%rax,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm14
        inc     %rax
        cmp     %rcx, %rax
        jb      .Linit

        test    %r15, %r15
        jz      .Ldone

.Liter:
        mov     8(%rsp), %rdi
        mov     0(%rsp), %rcx
        lea     (%rdi,%rcx,8), %rsi
        lea     (%rsi,%rcx,8), %rdi
        STENCIL

        mov     8(%rsp), %rdi
        mov     0(%rsp), %rcx
        lea     (%rdi,%rcx,8), %rsi
        lea     (%rsi,%rcx,8), %rdx

        xorpd   %xmm1, %xmm1
        xor     %eax, %eax
.Ldot:
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   (%rdx,%rax,8), %xmm0
        addsd   %xmm0, %xmm1
        inc     %rax
        cmp     %rcx, %rax
        jb      .Ldot

        movapd  %xmm14, %xmm2
        divsd   %xmm1, %xmm2

        xorpd   %xmm3, %xmm3
        xor     %eax, %eax
.Lupd:
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rbp,%rax,8), %xmm0
        movsd   %xmm0, (%rbp,%rax,8)
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%rdi,%rax,8), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi,%rax,8)
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm3
        inc     %rax
        cmp     %rcx, %rax
        jb      .Lupd

        movapd  %xmm3, %xmm4
        divsd   %xmm14, %xmm4
        xor     %eax, %eax
.Lpup:
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        cmp     %rcx, %rax
        jb      .Lpup

        movapd  %xmm3, %xmm14
        dec     %r15
        jnz     .Liter

.Ldone:
        movapd  %xmm14, %xmm0
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
