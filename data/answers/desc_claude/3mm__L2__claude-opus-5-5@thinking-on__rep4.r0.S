# mm3: G = (A*B)*(C*D)
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)

        .text

# MATMUL: X (m x n) = P (m x k) * Q (k x n), all row-major
#   r10 = m, r11 = n, r12 = k, r13 = X, r14 = P, r15 = Q
# clobbers: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, ymm0-ymm2
.macro MATMUL
        mov     %r11, %r8
        shl     $3, %r8                 # row stride of X and Q in bytes
        mov     %r11, %r9
        and     $-4, %r9                # n rounded down to multiple of 4
        mov     %r13, %rdi              # current X row
        mov     %r14, %rsi              # current P row
        mov     %r10, %rax              # rows remaining
.Li\@:
        # zero X row
        vxorpd  %ymm2, %ymm2, %ymm2
        xor     %ecx, %ecx
.Lz4\@:
        cmp     %r9, %rcx
        jae     .Lzt\@
        vmovupd %ymm2, (%rdi,%rcx,8)
        add     $4, %rcx
        jmp     .Lz4\@
.Lzt\@:
        cmp     %r11, %rcx
        jae     .Lzd\@
        vmovsd  %xmm2, (%rdi,%rcx,8)
        inc     %rcx
        jmp     .Lzt\@
.Lzd\@:
        mov     %r15, %rdx              # current Q row
        xor     %ebx, %ebx              # p
.Lp\@:
        vbroadcastsd (%rsi,%rbx,8), %ymm0
        xor     %ecx, %ecx
.Lj4\@:
        cmp     %r9, %rcx
        jae     .Ljt\@
        vmulpd  (%rdx,%rcx,8), %ymm0, %ymm1
        vaddpd  (%rdi,%rcx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rcx,8)
        add     $4, %rcx
        jmp     .Lj4\@
.Ljt\@:
        cmp     %r11, %rcx
        jae     .Ljd\@
        vmulsd  (%rdx,%rcx,8), %xmm0, %xmm1
        vaddsd  (%rdi,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        inc     %rcx
        jmp     .Ljt\@
.Ljd\@:
        add     %r8, %rdx
        inc     %rbx
        cmp     %r12, %rbx
        jb      .Lp\@
        add     %r8, %rdi
        lea     (%rsi,%r12,8), %rsi
        dec     %rax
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
        # stack args now: A=104, B=112, F=120, C=128, D=136, G=144 (%rsp)
        mov     %rdi, 0(%rsp)           # ni
        mov     %rsi, 8(%rsp)           # nj
        mov     %rdx, 16(%rsp)          # nk
        mov     %rcx, 24(%rsp)          # nl
        mov     %r8, 32(%rsp)           # nm
        mov     %r9, 40(%rsp)           # E

        # E = A * B   (ni x nj, inner nk)
        mov     0(%rsp), %r10
        mov     8(%rsp), %r11
        mov     16(%rsp), %r12
        mov     40(%rsp), %r13
        mov     104(%rsp), %r14
        mov     112(%rsp), %r15
        MATMUL

        # F = C * D   (nj x nl, inner nm)
        mov     8(%rsp), %r10
        mov     24(%rsp), %r11
        mov     32(%rsp), %r12
        mov     120(%rsp), %r13
        mov     128(%rsp), %r14
        mov     136(%rsp), %r15
        MATMUL

        # G = E * F   (ni x nl, inner nj)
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
