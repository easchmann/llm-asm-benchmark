# mm3: E = A*B, F = C*D, G = E*F
# SysV args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
#            stack: A, B, F, C, D, G

        .text

# Out[M x N] = X[M x K] * Y[K x N]
# Inputs: r10=M, r11=N, r12=K, r13=Out, r14=X, r15=Y
# Clobbers rax, rbx, rcx, rdx, rbp, r8, r9, r13, r14, ymm0-ymm2
        .macro MATMUL
        lea     (,%r11,8), %r8          # row stride of Out and Y, in bytes
        lea     (,%r12,8), %r9          # row stride of X, in bytes
        mov     %r11, %rcx
        and     $-4, %rcx               # N rounded down to a multiple of 4
        mov     %r10, %rbx              # row counter
        vxorpd  %ymm2, %ymm2, %ymm2
.Li\@:
        # zero the output row
        xor     %eax, %eax
.Lz4\@:
        cmp     %rcx, %rax
        jge     .Lz1\@
        vmovupd %ymm2, (%r13,%rax,8)
        add     $4, %rax
        jmp     .Lz4\@
.Lz1\@:
        cmp     %r11, %rax
        jge     .Lzd\@
        vmovsd  %xmm2, (%r13,%rax,8)
        inc     %rax
        jmp     .Lz1\@
.Lzd\@:
        xor     %ebp, %ebp              # k = 0
        mov     %r15, %rdx              # Y row pointer
.Lk\@:
        cmp     %r12, %rbp
        jge     .Lkd\@
        vbroadcastsd (%r14,%rbp,8), %ymm0
        xor     %eax, %eax
.Lj4\@:
        cmp     %rcx, %rax
        jge     .Lj1\@
        vmulpd  (%rdx,%rax,8), %ymm0, %ymm1
        vaddpd  (%r13,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        add     $4, %rax
        jmp     .Lj4\@
.Lj1\@:
        cmp     %r11, %rax
        jge     .Ljd\@
        vmulsd  (%rdx,%rax,8), %xmm0, %xmm1
        vaddsd  (%r13,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        inc     %rax
        jmp     .Lj1\@
.Ljd\@:
        add     %r8, %rdx
        inc     %rbp
        jmp     .Lk\@
.Lkd\@:
        add     %r8, %r13
        add     %r9, %r14
        dec     %rbx
        jnz     .Li\@
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp
        # locals: 0=ni, 8=nj, 16=nk, 24=nl, 32=nm, 40=E
        # stack args: 104=A, 112=B, 120=F, 128=C, 136=D, 144=G
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8, 32(%rsp)
        mov     %r9, 40(%rsp)

        # E = A * B  (ni x nj, K = nk)
        mov     0(%rsp), %r10
        mov     8(%rsp), %r11
        mov     16(%rsp), %r12
        mov     40(%rsp), %r13
        mov     104(%rsp), %r14
        mov     112(%rsp), %r15
        MATMUL

        # F = C * D  (nj x nl, K = nm)
        mov     8(%rsp), %r10
        mov     24(%rsp), %r11
        mov     32(%rsp), %r12
        mov     120(%rsp), %r13
        mov     128(%rsp), %r14
        mov     136(%rsp), %r15
        MATMUL

        # G = E * F  (ni x nl, K = nj)
        mov     0(%rsp), %r10
        mov     24(%rsp), %r11
        mov     8(%rsp), %r12
        mov     144(%rsp), %r13
        mov     40(%rsp), %r14
        mov     120(%rsp), %r15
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
