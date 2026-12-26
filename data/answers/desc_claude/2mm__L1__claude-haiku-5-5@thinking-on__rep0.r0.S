# mm2: tmp = alpha * A*B ; D = beta*D + tmp*C
# GNU as, AT&T syntax, x86-64 SysV.

        .macro ZERO dst, n
        xorpd   %xmm4, %xmm4
        xorl    %ecx, %ecx
        leaq    -2(\n), %rax
        jmp     1f
2:
        movupd  %xmm4, (\dst,%rcx,8)
        addq    $2, %rcx
1:
        cmpq    %rax, %rcx
        jle     2b
        cmpq    \n, %rcx
        jge     3f
        movsd   %xmm4, (\dst,%rcx,8)
3:
        .endm

        # dst[j] *= s   (s must hold the scalar broadcast in both lanes)
        .macro SCALE dst, n, s
        xorl    %ecx, %ecx
        leaq    -2(\n), %rax
        jmp     1f
2:
        movupd  (\dst,%rcx,8), %xmm5
        mulpd   \s, %xmm5
        movupd  %xmm5, (\dst,%rcx,8)
        addq    $2, %rcx
1:
        cmpq    %rax, %rcx
        jle     2b
        cmpq    \n, %rcx
        jge     3f
        movsd   (\dst,%rcx,8), %xmm5
        mulsd   \s, %xmm5
        movsd   %xmm5, (\dst,%rcx,8)
3:
        .endm

        # dst[j] += s * src[j]   (s must hold the scalar broadcast in both lanes)
        .macro AXPY dst, src, n, s
        xorl    %ecx, %ecx
        leaq    -2(\n), %rax
        jmp     1f
2:
        movupd  (\src,%rcx,8), %xmm4
        mulpd   \s, %xmm4
        movupd  (\dst,%rcx,8), %xmm5
        addpd   %xmm4, %xmm5
        movupd  %xmm5, (\dst,%rcx,8)
        addq    $2, %rcx
1:
        cmpq    %rax, %rcx
        jle     2b
        cmpq    \n, %rcx
        jge     3f
        movsd   (\src,%rcx,8), %xmm4
        mulsd   \s, %xmm4
        addsd   (\dst,%rcx,8), %xmm4
        movsd   %xmm4, (\dst,%rcx,8)
3:
        .endm

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        # Arguments:
        #   rdi=ni, rsi=nj, rdx=nk, rcx=nl
        #   xmm0=alpha, xmm1=beta
        #   r8=tmp, r9=A
        #   8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D  (at entry)
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # After 6 pushes: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
        movq    %rdi, %r12              # ni
        movq    %rsi, %r13              # nj
        movq    %rdx, %r14              # nk
        movq    %rcx, %r15              # nl
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C

        unpcklpd %xmm0, %xmm0           # broadcast alpha
        unpcklpd %xmm1, %xmm1           # broadcast beta

        # ---------------- Stage 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
        xorq    %rbx, %rbx              # i = 0
s1_i_loop:
        cmpq    %r12, %rbx
        jge     s1_end

        movq    %rbx, %rax
        imulq   %r13, %rax              # i*nj
        leaq    (%r8,%rax,8), %rdi      # rdi = &tmp[i][0]

        movq    %rbx, %rax
        imulq   %r14, %rax              # i*nk
        leaq    (%r9,%rax,8), %rsi      # rsi = &A[i][0]

        ZERO    %rdi, %r13              # tmp row = 0

        movq    %r10, %rbp              # rbp = &B[0][0]
        xorl    %edx, %edx              # k = 0
s1_k_loop:
        cmpq    %r14, %rdx
        jge     s1_k_end
        movsd   (%rsi,%rdx,8), %xmm3    # A[i][k]
        unpcklpd %xmm3, %xmm3
        AXPY    %rdi, %rbp, %r13, %xmm3 # tmp_row += A[i][k] * B_row_k
        leaq    (%rbp,%r13,8), %rbp     # next B row (stride nj)
        incq    %rdx
        jmp     s1_k_loop
s1_k_end:
        SCALE   %rdi, %r13, %xmm0       # tmp_row *= alpha

        incq    %rbx
        jmp     s1_i_loop
s1_end:

        # ---------------- Stage 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
        xorq    %rbx, %rbx              # i = 0
s2_i_loop:
        cmpq    %r12, %rbx
        jge     s2_end

        movq    %rbx, %rax
        imulq   %r15, %rax              # i*nl
        movq    72(%rsp), %rdi          # D base
        leaq    (%rdi,%rax,8), %rdi     # rdi = &D[i][0]

        movq    %rbx, %rax
        imulq   %r13, %rax              # i*nj
        leaq    (%r8,%rax,8), %rsi      # rsi = &tmp[i][0]

        SCALE   %rdi, %r15, %xmm1       # D_row *= beta

        movq    %r11, %rbp              # rbp = &C[0][0]
        xorl    %edx, %edx              # k = 0
s2_k_loop:
        cmpq    %r13, %rdx
        jge     s2_k_end
        movsd   (%rsi,%rdx,8), %xmm3    # tmp[i][k]
        unpcklpd %xmm3, %xmm3
        AXPY    %rdi, %rbp, %r15, %xmm3 # D_row += tmp[i][k] * C_row_k
        leaq    (%rbp,%r15,8), %rbp     # next C row (stride nl)
        incq    %rdx
        jmp     s2_k_loop
s2_k_end:
        incq    %rbx
        jmp     s2_i_loop
s2_end:

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
