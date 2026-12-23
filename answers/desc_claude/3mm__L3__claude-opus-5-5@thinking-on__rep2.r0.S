# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# E = A*B   (ni x nj, inner nk)
# F = C*D   (nj x nl, inner nm)
# G = E*F   (ni x nl, inner nj)

        .text

# MATMUL: Z(MxN) = X(MxK) * Y(KxN)
#   rdi = X, rsi = Y, rdx = Z, rcx = M, r8 = K, r9 = N
#   clobbers rax, rbx, r10, r11, r12, r13, ymm0-ymm4
.macro MATMUL
        lea     (,%r9,8), %r12          # row stride of Y and Z (bytes)
        lea     (,%r8,8), %r13          # row stride of X (bytes)
        vxorpd  %ymm0, %ymm0, %ymm0
.Li\@:
        # ---- zero row of Z ----
        xorl    %eax, %eax
.Lz4\@:
        lea     4(%rax), %rbx
        cmp     %r9, %rbx
        ja      .Lz1\@
        vmovupd %ymm0, (%rdx,%rax,8)
        mov     %rbx, %rax
        jmp     .Lz4\@
.Lz1\@:
        cmp     %r9, %rax
        jae     .Lzd\@
        vmovsd  %xmm0, (%rdx,%rax,8)
        inc     %rax
        jmp     .Lz1\@
.Lzd\@:
        # ---- k loop ----
        xorl    %r10d, %r10d            # k
        mov     %rsi, %r11              # Y row pointer
.Lk\@:
        vbroadcastsd (%rdi,%r10,8), %ymm1
        xorl    %eax, %eax              # j
.Lj8\@:
        lea     8(%rax), %rbx
        cmp     %r9, %rbx
        ja      .Lj4\@
        vmulpd  (%r11,%rax,8), %ymm1, %ymm2
        vmulpd  32(%r11,%rax,8), %ymm1, %ymm3
        vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
        vmovupd %ymm2, (%rdx,%rax,8)
        vmovupd %ymm3, 32(%rdx,%rax,8)
        mov     %rbx, %rax
        jmp     .Lj8\@
.Lj4\@:
        lea     4(%rax), %rbx
        cmp     %r9, %rbx
        ja      .Lj1\@
        vmulpd  (%r11,%rax,8), %ymm1, %ymm2
        vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rax,8)
        mov     %rbx, %rax
.Lj1\@:
        cmp     %r9, %rax
        jae     .Lkend\@
        vmulsd  (%r11,%rax,8), %xmm1, %xmm2
        vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rax,8)
        inc     %rax
        jmp     .Lj1\@
.Lkend\@:
        add     %r12, %r11
        inc     %r10
        cmp     %r8, %r10
        jb      .Lk\@
        # ---- next row ----
        add     %r13, %rdi
        add     %r12, %rdx
        dec     %rcx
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
        sub     $56, %rsp
        # saved args
        mov     %rdi, 0(%rsp)           # ni
        mov     %rsi, 8(%rsp)           # nj
        mov     %rdx, 16(%rsp)          # nk
        mov     %rcx, 24(%rsp)          # nl
        mov     %r8, 32(%rsp)           # nm
        mov     %r9, 40(%rsp)           # E
        # stack args: A=112, B=120, F=128, C=136, D=144, G=152

        # ---- E = A * B : M=ni, K=nk, N=nj ----
        mov     112(%rsp), %rdi
        mov     120(%rsp), %rsi
        mov     40(%rsp), %rdx
        mov     0(%rsp), %rcx
        mov     16(%rsp), %r8
        mov     8(%rsp), %r9
        MATMUL

        # ---- F = C * D : M=nj, K=nm, N=nl ----
        mov     136(%rsp), %rdi
        mov     144(%rsp), %rsi
        mov     128(%rsp), %rdx
        mov     8(%rsp), %rcx
        mov     32(%rsp), %r8
        mov     24(%rsp), %r9
        MATMUL

        # ---- G = E * F : M=ni, K=nj, N=nl ----
        mov     40(%rsp), %rdi
        mov     128(%rsp), %rsi
        mov     152(%rsp), %rdx
        mov     0(%rsp), %rcx
        mov     8(%rsp), %r8
        mov     24(%rsp), %r9
        MATMUL

        vzeroupper
        add     $56, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
