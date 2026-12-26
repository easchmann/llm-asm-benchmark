        .text
        .globl  cg
        .type   cg, @function

# apply: rdi = u, rsi = v; uses r12=nx, r13=ny, r14=nz; xmm1 = 6.0
apply:
        mov     %r13, %r8
        imul    %r14, %r8              # plane = ny*nz
        xor     %r9d, %r9d             # i
        xor     %r11d, %r11d           # c
.Lai:
        xor     %r10d, %r10d           # j
.Laj:
        xor     %ecx, %ecx             # k
.Lak:
        movsd   (%rdi,%r11,8), %xmm0
        mulsd   %xmm1, %xmm0
        test    %r9, %r9
        jz      1f
        mov     %r11, %rax
        sub     %r8, %rax
        subsd   (%rdi,%rax,8), %xmm0
1:      lea     1(%r9), %rax
        cmp     %r12, %rax
        jge     2f
        mov     %r11, %rax
        add     %r8, %rax
        subsd   (%rdi,%rax,8), %xmm0
2:      test    %r10, %r10
        jz      3f
        mov     %r11, %rax
        sub     %r14, %rax
        subsd   (%rdi,%rax,8), %xmm0
3:      lea     1(%r10), %rax
        cmp     %r13, %rax
        jge     4f
        mov     %r11, %rax
        add     %r14, %rax
        subsd   (%rdi,%rax,8), %xmm0
4:      test    %rcx, %rcx
        jz      5f
        subsd   -8(%rdi,%r11,8), %xmm0
5:      lea     1(%rcx), %rax
        cmp     %r14, %rax
        jge     6f
        subsd   8(%rdi,%r11,8), %xmm0
6:      movsd   %xmm0, (%rsi,%r11,8)
        inc     %r11
        inc     %rcx
        cmp     %r14, %rcx
        jl      .Lak
        inc     %r10
        cmp     %r13, %r10
        jl      .Laj
        inc     %r9
        cmp     %r12, %r9
        jl      .Lai
        ret

# dot: rdi = a, rsi = b, rdx = n; result in xmm0
dot:
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
        test    %rdx, %rdx
        jle     2f
1:      movsd   (%rdi,%rax,8), %xmm2
        mulsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm0
        inc     %rax
        cmp     %rdx, %rax
        jl      1b
2:      ret

cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $56, %rsp
        mov     %rdi, %r12
        mov     %rsi, %r13
        mov     %rdx, %r14
        mov     %rcx, %r15
        mov     %r8, %rbx
        mov     %r9, %rbp
        mov     112(%rsp), %rax        # work
        mov     %r12, %rcx
        imul    %r13, %rcx
        imul    %r14, %rcx             # n
        mov     %rcx, 8(%rsp)
        mov     %rax, 16(%rsp)         # r
        lea     (%rax,%rcx,8), %rdx
        mov     %rdx, 24(%rsp)         # p
        lea     (%rdx,%rcx,8), %rdx
        mov     %rdx, 32(%rsp)         # q
        mov     $6, %eax
        cvtsi2sd %eax, %xmm1

        mov     %rbp, %rdi
        mov     32(%rsp), %rsi
        call    apply

        mov     8(%rsp), %rcx
        mov     16(%rsp), %rdi
        mov     24(%rsp), %rsi
        mov     32(%rsp), %rdx
        xor     %eax, %eax
1:      cmp     %rcx, %rax
        jge     2f
        movsd   (%rbx,%rax,8), %xmm0
        subsd   (%rdx,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        jmp     1b
2:      mov     16(%rsp), %rdi
        mov     %rdi, %rsi
        mov     8(%rsp), %rdx
        call    dot
        movsd   %xmm0, 0(%rsp)         # rr

        xor     %r10d, %r10d           # it (kept in stack slot too)
        mov     %r10, 48(%rsp)
.Lit:
        mov     48(%rsp), %rax
        cmp     %r15, %rax
        jge     .Ldone
        mov     24(%rsp), %rdi
        mov     32(%rsp), %rsi
        call    apply
        mov     24(%rsp), %rdi
        mov     32(%rsp), %rsi
        mov     8(%rsp), %rdx
        call    dot
        movsd   0(%rsp), %xmm2
        divsd   %xmm0, %xmm2           # alpha
        movsd   %xmm2, 40(%rsp)
        mov     8(%rsp), %rcx
        mov     16(%rsp), %rdi         # r
        mov     24(%rsp), %rsi         # p
        mov     32(%rsp), %rdx         # q
        xor     %eax, %eax
1:      cmp     %rcx, %rax
        jge     2f
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rbp,%rax,8), %xmm0
        movsd   %xmm0, (%rbp,%rax,8)
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%rdi,%rax,8), %xmm3
        subsd   %xmm0, %xmm3
        movsd   %xmm3, (%rdi,%rax,8)
        inc     %rax
        jmp     1b
2:      mov     16(%rsp), %rdi
        mov     %rdi, %rsi
        mov     8(%rsp), %rdx
        call    dot
        movapd  %xmm0, %xmm2           # rr_new
        movapd  %xmm0, %xmm3
        divsd   0(%rsp), %xmm3         # beta
        movsd   %xmm2, 0(%rsp)
        mov     8(%rsp), %rcx
        mov     16(%rsp), %rdi
        mov     24(%rsp), %rsi
        xor     %eax, %eax
3:      cmp     %rcx, %rax
        jge     4f
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        jmp     3b
4:      incq    48(%rsp)
        jmp     .Lit
.Ldone:
        movsd   0(%rsp), %xmm0
        add     $56, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
