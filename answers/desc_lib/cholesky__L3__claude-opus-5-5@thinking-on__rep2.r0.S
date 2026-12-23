# long cholesky(long n, double *A)
# rdi = n, rsi = A (row-major n x n)
# Returns 0 on success, or k+1 for the first non-positive-definite leading block.

        .text

# DOT p, q : xmm0 = sum_{k < r8} p[k]*q[k]
# clobbers rax, rcx, ymm0, ymm1
.macro DOT p, q
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %ecx, %ecx
        movq    %r8, %rax
        andq    $-4, %rax
1:
        cmpq    %rax, %rcx
        jge     2f
        vmovupd (\p,%rcx,8), %ymm1
        vmulpd  (\q,%rcx,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     1b
2:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
3:
        cmpq    %r8, %rcx
        jge     4f
        vmovsd  (\p,%rcx,8), %xmm1
        vmulsd  (\q,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        jmp     3b
4:
.endm

        .globl  cholesky
        .type   cholesky, @function
cholesky:
        leaq    0(,%rdi,8), %rdx        # row stride in bytes
        xorl    %r8d, %r8d              # j = 0
        movq    %rsi, %r9               # r9 = &A[j][0]

.Lloop_j:
        cmpq    %rdi, %r8
        jge     .Ldone

        # s = A[j][j] - sum_{k<j} L[j][k]^2
        DOT     %r9, %r9
        vmovsd  (%r9,%r8,8), %xmm2
        vsubsd  %xmm0, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vucomisd %xmm3, %xmm2
        jbe     .Lfail                  # s <= 0 or NaN
        vsqrtsd %xmm2, %xmm2, %xmm4     # d = sqrt(s)
        vmovsd  %xmm4, (%r9,%r8,8)

        leaq    (%r9,%rdx), %r10        # r10 = &A[i][0], i = j+1
        leaq    1(%r8), %r11            # i = j+1
.Lloop_i:
        cmpq    %rdi, %r11
        jge     .Lnext_j
        DOT     %r10, %r9
        vmovsd  (%r10,%r8,8), %xmm2
        vsubsd  %xmm0, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r8,8)
        addq    %rdx, %r10
        incq    %r11
        jmp     .Lloop_i

.Lnext_j:
        incq    %r8
        addq    %rdx, %r9
        jmp     .Lloop_j

.Ldone:
        xorl    %eax, %eax
        vzeroupper
        ret

.Lfail:
        leaq    1(%r8), %rax
        vzeroupper
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
