# mm3: G = (A*B) * (C*D)
#   E = A*B   : ni x nj, inner nk
#   F = C*D   : nj x nl, inner nm
#   G = E*F   : ni x nl, inner nj
#
# SysV x86-64 args:
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   stack: 16(%rbp)=A 24=B 32=F 40=C 48=D 56=G   (after push %rbp; mov %rsp,%rbp)

        .text
        .globl  mm3
        .type   mm3, @function

# MATMUL P, R, Q, OUT, X, Y
#   OUT[P x Q] = X[P x R] * Y[R x Q]   (row-major, OUT zeroed first)
#   Each argument is a memory operand holding the value.
.macro MATMUL P, R, Q, OUT, X, Y
        mov     \P, %rbx            # rbx = P (rows)
        mov     \R, %r12            # r12 = R (inner)
        mov     \Q, %r13            # r13 = Q (cols)
        mov     \OUT, %rsi          # rsi = OUT base
        mov     \X, %rdi            # rdi = X base
        mov     \Y, %rdx            # rdx = Y base

        # zero OUT: P*Q doubles
        mov     %rbx, %rax
        imul    %r13, %rax
        xor     %ecx, %ecx
        xorpd   %xmm0, %xmm0
1:      cmp     %rax, %rcx
        jge     2f
        movsd   %xmm0, (%rsi,%rcx,8)
        inc     %rcx
        jmp     1b
2:
        xor     %r8, %r8            # i = 0
3:      cmp     %rbx, %r8
        jge     9f
        mov     %r8, %r14
        imul    %r13, %r14
        lea     (%rsi,%r14,8), %r14 # r14 = &OUT[i][0]

        xor     %r9, %r9            # k = 0
4:      cmp     %r12, %r9
        jge     8f
        # xmm0 = broadcast X[i][k]
        mov     %r8, %rax
        imul    %r12, %rax
        add     %r9, %rax
        movsd   (%rdi,%rax,8), %xmm0
        unpcklpd %xmm0, %xmm0
        # r15 = &Y[k][0]
        mov     %r9, %r15
        imul    %r13, %r15
        lea     (%rdx,%r15,8), %r15

        xor     %r10, %r10          # j = 0
5:      lea     2(%r10), %rax
        cmp     %r13, %rax
        jg      6f
        movupd  (%r15,%r10,8), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  (%r14,%r10,8), %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%r14,%r10,8)
        add     $2, %r10
        jmp     5b
6:      cmp     %r13, %r10          # scalar tail
        jge     7f
        movsd   (%r15,%r10,8), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%r14,%r10,8), %xmm1
        movsd   %xmm1, (%r14,%r10,8)
7:      inc     %r9
        jmp     4b
8:      inc     %r8
        jmp     3b
9:
.endm

mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $144, %rsp

        # locals (relative to rbp)
        mov     %rdi, -48(%rbp)     # ni
        mov     %rsi, -56(%rbp)     # nj
        mov     %rdx, -64(%rbp)     # nk
        mov     %rcx, -72(%rbp)     # nl
        mov     %r8,  -80(%rbp)     # nm
        mov     %r9,  -88(%rbp)     # E
        mov     16(%rbp), %rax
        mov     %rax, -96(%rbp)     # A
        mov     24(%rbp), %rax
        mov     %rax, -104(%rbp)    # B
        mov     32(%rbp), %rax
        mov     %rax, -112(%rbp)    # F
        mov     40(%rbp), %rax
        mov     %rax, -120(%rbp)    # C
        mov     48(%rbp), %rax
        mov     %rax, -128(%rbp)    # D
        mov     56(%rbp), %rax
        mov     %rax, -136(%rbp)    # G

        # E = A * B   (ni x nk) * (nk x nj)
        MATMUL  -48(%rbp), -64(%rbp), -56(%rbp), -88(%rbp), -96(%rbp), -104(%rbp)

        # F = C * D   (nj x nm) * (nm x nl)
        MATMUL  -56(%rbp), -80(%rbp), -72(%rbp), -112(%rbp), -120(%rbp), -128(%rbp)

        # G = E * F   (ni x nj) * (nj x nl)
        MATMUL  -48(%rbp), -56(%rbp), -72(%rbp), -136(%rbp), -88(%rbp), -112(%rbp)

        add     $144, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
