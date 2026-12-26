        .text
        .globl  mm3
        .type   mm3, @function

# Register usage inside MATMUL:
#   r10 = M, r11 = N, r12 = K, r13 = X, r14 = Y, r15 = Out
#   rbp = N & ~3, rax = i, rbx = k, rcx = j
#   rdx = &Out[i][0], r8 = &X[i][0], r9 = &Y[k][0]
.macro MATMUL
        mov     %r11, %rbp
        and     $-4, %rbp
        xor     %eax, %eax
.Li\@:
        cmp     %r10, %rax
        jge     .Ldone\@
        mov     %rax, %rdx
        imul    %r11, %rdx
        lea     (%r15,%rdx,8), %rdx
        mov     %rax, %r8
        imul    %r12, %r8
        lea     (%r13,%r8,8), %r8
        # zero output row
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %ecx, %ecx
.Lz\@:
        cmp     %rbp, %rcx
        jge     .Lzt\@
        vmovupd %ymm0, (%rdx,%rcx,8)
        add     $4, %rcx
        jmp     .Lz\@
.Lzt\@:
        cmp     %r11, %rcx
        jge     .Lzd\@
        vmovsd  %xmm0, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lzt\@
.Lzd\@:
        xor     %ebx, %ebx
        mov     %r14, %r9
.Lk\@:
        cmp     %r12, %rbx
        jge     .Lkd\@
        vbroadcastsd (%r8,%rbx,8), %ymm1
        xor     %ecx, %ecx
.Lj\@:
        cmp     %rbp, %rcx
        jge     .Ljt\@
        vmulpd  (%r9,%rcx,8), %ymm1, %ymm2
        vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rcx,8)
        add     $4, %rcx
        jmp     .Lj\@
.Ljt\@:
        cmp     %r11, %rcx
        jge     .Ljd\@
        vmulsd  (%r9,%rcx,8), %xmm1, %xmm2
        vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Ljt\@
.Ljd\@:
        lea     (%r9,%r11,8), %r9
        inc     %rbx
        jmp     .Lk\@
.Lkd\@:
        inc     %rax
        jmp     .Li\@
.Ldone\@:
.endm

mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp
        # saved args
        mov     %rdi, 0(%rsp)           # ni
        mov     %rsi, 8(%rsp)           # nj
        mov     %rdx, 16(%rsp)          # nk
        mov     %rcx, 24(%rsp)          # nl
        mov     %r8, 32(%rsp)           # nm
        mov     %r9, 40(%rsp)           # E
        # stack args: A=104, B=112, F=120, C=128, D=136, G=144

        # E = A * B : M=ni, N=nj, K=nk
        mov     0(%rsp), %r10
        mov     8(%rsp), %r11
        mov     16(%rsp), %r12
        mov     104(%rsp), %r13
        mov     112(%rsp), %r14
        mov     40(%rsp), %r15
        MATMUL

        # F = C * D : M=nj, N=nl, K=nm
        mov     8(%rsp), %r10
        mov     24(%rsp), %r11
        mov     32(%rsp), %r12
        mov     128(%rsp), %r13
        mov     136(%rsp), %r14
        mov     120(%rsp), %r15
        MATMUL

        # G = E * F : M=ni, N=nl, K=nj
        mov     0(%rsp), %r10
        mov     24(%rsp), %r11
        mov     8(%rsp), %r12
        mov     40(%rsp), %r13
        mov     120(%rsp), %r14
        mov     144(%rsp), %r15
        MATMUL

        vzeroupper
        add     $48, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
