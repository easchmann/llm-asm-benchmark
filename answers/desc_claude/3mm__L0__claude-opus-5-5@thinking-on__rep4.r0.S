# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Computes E = A*B, then F = C*D, then G = E*F, using an i-k-j loop
# order with AVX vectorization over j.
#
# For each output element, the products are added in increasing k order,
# starting from 0.0. This gives the same floating-point result as the
# reference loops. Separate mul and add are used on purpose (no FMA).

        .text

# Macro: X (n x p) = Y (n x q) * Z (q x p)
# Inputs:  r8 = n, r9 = q, r10 = p, r11 = X, r12 = Y, r13 = Z
# Clobbers: rax, rbx, rcx, rdx, rsi, rdi, rbp, r14, r15, ymm0-ymm2
.macro MATMUL
        mov     %r10, %rdi
        shl     $3, %rdi                # rdi = p*8 (row stride of X and Z)
        mov     %r9, %rsi
        shl     $3, %rsi                # rsi = q*8 (row stride of Y)
        mov     %r10, %rdx
        and     $-4, %rdx               # rdx = p rounded down to a multiple of 4
        mov     %r11, %rbx              # rbx = current X row
        mov     %r12, %rcx              # rcx = current Y row
        xor     %r14, %r14              # i = 0
.Li\@:
        # zero the X row
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rax, %rax
        cmp     %rdx, %rax
        jge     .Lzt\@
.Lzv\@:
        vmovupd %ymm0, (%rbx,%rax,8)
        add     $4, %rax
        cmp     %rdx, %rax
        jl      .Lzv\@
.Lzt\@:
        cmp     %r10, %rax
        jge     .Lzd\@
.Lzs\@:
        vmovsd  %xmm0, (%rbx,%rax,8)
        inc     %rax
        cmp     %r10, %rax
        jl      .Lzs\@
.Lzd\@:
        # k loop
        mov     %r13, %rbp              # rbp = current Z row
        xor     %r15, %r15              # k = 0
.Lk\@:
        vbroadcastsd (%rcx,%r15,8), %ymm1
        xor     %rax, %rax
        cmp     %rdx, %rax
        jge     .Ljt\@
.Ljv\@:
        vmulpd  (%rbp,%rax,8), %ymm1, %ymm2
        vaddpd  (%rbx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rax,8)
        add     $4, %rax
        cmp     %rdx, %rax
        jl      .Ljv\@
.Ljt\@:
        cmp     %r10, %rax
        jge     .Ljd\@
.Ljs\@:
        vmulsd  (%rbp,%rax,8), %xmm1, %xmm2
        vaddsd  (%rbx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx,%rax,8)
        inc     %rax
        cmp     %r10, %rax
        jl      .Ljs\@
.Ljd\@:
        add     %rdi, %rbp
        inc     %r15
        cmp     %r9, %r15
        jl      .Lk\@

        add     %rdi, %rbx
        add     %rsi, %rcx
        inc     %r14
        cmp     %r8, %r14
        jl      .Li\@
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
        # Local slots: ni=0, nj=8, nk=16, nl=24, nm=32, E=40
        # Stack args:  A=104, B=112, F=120, C=128, D=136, G=144
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8, 32(%rsp)
        mov     %r9, 40(%rsp)

        # E = A * B : n=ni, q=nk, p=nj
        mov     0(%rsp), %r8
        mov     16(%rsp), %r9
        mov     8(%rsp), %r10
        mov     40(%rsp), %r11
        mov     104(%rsp), %r12
        mov     112(%rsp), %r13
        MATMUL

        # F = C * D : n=nj, q=nm, p=nl
        mov     8(%rsp), %r8
        mov     32(%rsp), %r9
        mov     24(%rsp), %r10
        mov     120(%rsp), %r11
        mov     128(%rsp), %r12
        mov     136(%rsp), %r13
        MATMUL

        # G = E * F : n=ni, q=nj, p=nl
        mov     0(%rsp), %r8
        mov     8(%rsp), %r9
        mov     24(%rsp), %r10
        mov     144(%rsp), %r11
        mov     40(%rsp), %r12
        mov     120(%rsp), %r13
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
