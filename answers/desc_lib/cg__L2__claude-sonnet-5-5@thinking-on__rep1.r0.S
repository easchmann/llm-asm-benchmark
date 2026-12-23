        .text
        .globl  cg
        .type   cg, @function

# STENCIL: rax = input ptr, r10 = output ptr. Computes out = A*in.
# Clobbers rax, r10, r11, rcx, rbx, r12, r13, xmm0, xmm15.
# Keeps rdi=nx, rsi=ny, rdx=nz, rbp=ny*nz.
.macro STENCIL
        mov     %rdx, %r12
        neg     %r12
        shl     $3, %r12
        mov     %rbp, %r13
        neg     %r13
        shl     $3, %r13
        mov     $6, %r11d
        cvtsi2sd %r11d, %xmm15
        mov     $1, %r11
7:
        mov     $1, %rcx
8:
        mov     $1, %rbx
9:
        movsd   (%rax), %xmm0
        mulsd   %xmm15, %xmm0
        cmp     $1, %rbx
        jbe     1f
        subsd   -8(%rax), %xmm0
1:
        cmp     %rdx, %rbx
        jae     2f
        subsd   8(%rax), %xmm0
2:
        cmp     $1, %rcx
        jbe     3f
        subsd   (%rax,%r12), %xmm0
3:
        cmp     %rsi, %rcx
        jae     4f
        subsd   (%rax,%rdx,8), %xmm0
4:
        cmp     $1, %r11
        jbe     5f
        subsd   (%rax,%r13), %xmm0
5:
        cmp     %rdi, %r11
        jae     6f
        subsd   (%rax,%rbp,8), %xmm0
6:
        movsd   %xmm0, (%r10)
        add     $8, %rax
        add     $8, %r10
        inc     %rbx
        cmp     %rdx, %rbx
        jbe     9b
        inc     %rcx
        cmp     %rsi, %rcx
        jbe     8b
        inc     %r11
        cmp     %rdi, %r11
        jbe     7b
.endm

cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp
        # work arg at 120(%rsp)
        mov     120(%rsp), %rax
        mov     %rcx, 0(%rsp)           # iters
        mov     %rdx, %rbp
        imul    %rsi, %rbp              # ny*nz
        mov     %rbp, %rcx
        imul    %rdi, %rcx              # n
        mov     %rcx, 8(%rsp)
        mov     %rax, 16(%rsp)          # r
        lea     (%rax,%rcx,8), %r10
        mov     %r10, 24(%rsp)          # p
        lea     (%r10,%rcx,8), %r11
        mov     %r11, 32(%rsp)          # Ap

        # Ap = A x
        mov     %r9, %rax
        mov     32(%rsp), %r10
        STENCIL

        # r = b - Ax ; p = r ; rr = r.r
        mov     16(%rsp), %rax
        mov     24(%rsp), %r10
        mov     32(%rsp), %r11
        mov     8(%rsp), %rcx
        xorpd   %xmm8, %xmm8
        xor     %ebx, %ebx
10:
        movsd   (%r8,%rbx,8), %xmm0
        subsd   (%r11,%rbx,8), %xmm0
        movsd   %xmm0, (%rax,%rbx,8)
        movsd   %xmm0, (%r10,%rbx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm8
        inc     %rbx
        cmp     %rcx, %rbx
        jb      10b

20:     # main iteration loop
        cmpq    $0, 0(%rsp)
        jle     90f
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm8
        je      90f
        mov     24(%rsp), %rax
        mov     32(%rsp), %r10
        STENCIL
        mov     24(%rsp), %r10
        mov     32(%rsp), %r11
        mov     8(%rsp), %rcx
        xorpd   %xmm1, %xmm1
        xor     %ebx, %ebx
21:
        movsd   (%r10,%rbx,8), %xmm0
        mulsd   (%r11,%rbx,8), %xmm0
        addsd   %xmm0, %xmm1
        inc     %rbx
        cmp     %rcx, %rbx
        jb      21b
        movapd  %xmm8, %xmm9
        divsd   %xmm1, %xmm9            # alpha

        mov     16(%rsp), %rax
        xorpd   %xmm10, %xmm10
        xor     %ebx, %ebx
22:
        movsd   (%r10,%rbx,8), %xmm0
        movsd   (%r11,%rbx,8), %xmm1
        movsd   (%r9,%rbx,8), %xmm2
        mulsd   %xmm9, %xmm0
        addsd   %xmm0, %xmm2
        movsd   %xmm2, (%r9,%rbx,8)
        mulsd   %xmm9, %xmm1
        movsd   (%rax,%rbx,8), %xmm4
        subsd   %xmm1, %xmm4
        movsd   %xmm4, (%rax,%rbx,8)
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm10
        inc     %rbx
        cmp     %rcx, %rbx
        jb      22b

        movapd  %xmm10, %xmm11
        divsd   %xmm8, %xmm11           # beta
        xor     %ebx, %ebx
23:
        movsd   (%r10,%rbx,8), %xmm0
        mulsd   %xmm11, %xmm0
        addsd   (%rax,%rbx,8), %xmm0
        movsd   %xmm0, (%r10,%rbx,8)
        inc     %rbx
        cmp     %rcx, %rbx
        jb      23b
        movapd  %xmm10, %xmm8
        decq    0(%rsp)
        jmp     20b

90:
        movapd  %xmm8, %xmm0
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
