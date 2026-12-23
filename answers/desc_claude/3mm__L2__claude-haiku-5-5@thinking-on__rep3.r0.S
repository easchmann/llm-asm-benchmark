# mm3: G = (A*B) * (C*D)
#   E = A*B   (ni x nj)   uses A (ni x nk), B (nk x nj)
#   F = C*D   (nj x nl)   uses C (nj x nm), D (nm x nl)
#   G = E*F   (ni x nl)
#
# System V AMD64 ABI:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
#   stack: A, B, F, C, D, G (8(%rsp) onward at entry)
#
# Plain scalar SSE2 triple loop (i, k, j order), no calls, no AVX-512.

        .text
        .globl  mm3
        .type   mm3, @function

# MATMUL dst, x, y, m, k, n
#   Computes dst[m x n] = x[m x k] * y[k x n], row-major.
#   Each argument is a byte offset into the local frame (relative to %rsp)
#   where the pointer or dimension is stored.
#   Clobbers: rax, rcx, rdx, r8-r10, r12-r15, rbx, rbp, xmm0-xmm2.
        .macro MATMUL dst, xa, yb, mm, kk, nn
        mov     \dst(%rsp), %r8        # dst base
        mov     \xa(%rsp),  %r9        # x base
        mov     \yb(%rsp),  %r10       # y base
        mov     \mm(%rsp),  %r13       # m
        mov     \kk(%rsp),  %r14       # k
        mov     \nn(%rsp),  %r15       # n

        # Zero dst[0 .. m*n-1]
        mov     %r13, %rcx
        imul    %r15, %rcx
        xor     %eax, %eax
        pxor    %xmm0, %xmm0
1:      cmp     %rcx, %rax
        jge     2f
        movsd   %xmm0, (%r8,%rax,8)
        inc     %rax
        jmp     1b

2:      # for i in [0, m)
        xor     %ebx, %ebx
3:      cmp     %r13, %rbx
        jge     9f
        # for k in [0, k)
        xor     %ebp, %ebp
4:      cmp     %r14, %rbp
        jge     8f
        # xmm1 = x[i*k + kk]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %rbp, %rax
        movsd   (%r9,%rax,8), %xmm1
        # for j in [0, n): dst[i*n + j] += xmm1 * y[kk*n + j]
        xor     %r12d, %r12d
5:      cmp     %r15, %r12
        jge     7f
        mov     %rbx, %rax
        imul    %r15, %rax
        add     %r12, %rax             # rax = i*n + j
        mov     %rbp, %rdx
        imul    %r15, %rdx
        add     %r12, %rdx             # rdx = k*n + j
        movsd   (%r10,%rdx,8), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   (%r8,%rax,8), %xmm2
        movsd   %xmm2, (%r8,%rax,8)
        inc     %r12
        jmp     5b
7:      inc     %rbp
        jmp     4b
8:      inc     %rbx
        jmp     3b
9:
        .endm

mm3:
        # Save callee-saved registers
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        # Local frame (12 quad slots)
        sub     $96, %rsp

        # Frame layout:
        #   0:ni  8:nj  16:nk  24:nl  32:nm  40:E
        #   48:A  56:B  64:F   72:C   80:D   88:G

        # Register arguments
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)

        # Stack arguments: after 6 pushes and 96 bytes of frame,
        # the 7th argument (A) is at 152(%rsp), then B, F, C, D, G at +8 each.
        mov     152(%rsp), %rax
        mov     %rax, 48(%rsp)         # A
        mov     160(%rsp), %rax
        mov     %rax, 56(%rsp)         # B
        mov     168(%rsp), %rax
        mov     %rax, 64(%rsp)         # F
        mov     176(%rsp), %rax
        mov     %rax, 72(%rsp)         # C
        mov     184(%rsp), %rax
        mov     %rax, 80(%rsp)         # D
        mov     192(%rsp), %rax
        mov     %rax, 88(%rsp)         # G

        # E (ni x nj) = A (ni x nk) * B (nk x nj)
        MATMUL  40, 48, 56, 0, 16, 8

        # F (nj x nl) = C (nj x nm) * D (nm x nl)
        MATMUL  64, 72, 80, 8, 32, 24

        # G (ni x nl) = E (ni x nj) * F (nj x nl)
        MATMUL  88, 40, 64, 0, 8, 24

        # Epilogue
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
