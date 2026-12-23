# mm3: G = (A*B)*(C*D) in x86-64 assembly (GNU as, AT&T syntax, System V ABI)
#
# Signature:
#   void mm3(long ni, long nj, long nk, long nl, long nm,
#            double *E, const double *A, const double *B, double *F,
#            const double *C, const double *D, double *G)
#
# Register arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Stack arguments (at entry): 8=A, 16=B, 24=F, 32=C, 40=D, 48=G
#
# Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
# Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
# Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# Uses only scalar SSE2 double-precision instructions and makes no calls.

        .text
        .globl  mm3
        .type   mm3, @function

# Generic row-major matrix multiply body.
# Input registers (set by caller before expanding):
#   r12 = P (rows of X / rows of result)
#   r13 = Q (inner dimension)
#   r14 = R (columns of Y / columns of result)
#   rbx = X base, rbp = Y base, r15 = OUT base
# Computes OUT[i*R + j] = sum_k X[i*Q + k] * Y[k*R + j].
# Clobbers: rax, r8, r9, r10, xmm0, xmm1, xmm2.
        .macro MATMUL_BODY
        xor     %r8, %r8                # i = 0
1:      cmp     %r12, %r8
        jge     9f                      # i >= P -> done
        xor     %r9, %r9                # j = 0
2:      cmp     %r14, %r9
        jge     8f                      # j >= R -> next i
        xorpd   %xmm0, %xmm0            # acc = 0
        xor     %r10, %r10              # k = 0
3:      cmp     %r13, %r10
        jge     4f                      # k >= Q -> store
        mov     %r8, %rax               # rax = i*Q + k
        imul    %r13, %rax
        add     %r10, %rax
        movsd   (%rbx,%rax,8), %xmm1    # xmm1 = X[i][k]
        mov     %r10, %rax              # rax = k*R + j
        imul    %r14, %rax
        add     %r9, %rax
        movsd   (%rbp,%rax,8), %xmm2    # xmm2 = Y[k][j]
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0            # acc += X[i][k]*Y[k][j]
        inc     %r10
        jmp     3b
4:      mov     %r8, %rax               # rax = i*R + j
        imul    %r14, %rax
        add     %r9, %rax
        movsd   %xmm0, (%r15,%rax,8)    # OUT[i][j] = acc
        inc     %r9
        jmp     2b
8:      inc     %r8
        jmp     1b
9:
        .endm

mm3:
        # Save callee-saved registers.
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $112, %rsp              # local frame

        # Spill the arguments into the frame.
        # Frame layout:
        #   0=ni 8=nj 16=nk 24=nl 32=nm 40=E 48=A 56=B 64=F 72=C 80=D 88=G
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)

        # Stack arguments: after 6 pushes and sub $112,
        # the original 8(%rsp) is at 168(%rsp), and so on.
        mov     168(%rsp), %rax         # A
        mov     %rax, 48(%rsp)
        mov     176(%rsp), %rax         # B
        mov     %rax, 56(%rsp)
        mov     184(%rsp), %rax         # F
        mov     %rax, 64(%rsp)
        mov     192(%rsp), %rax         # C
        mov     %rax, 72(%rsp)
        mov     200(%rsp), %rax         # D
        mov     %rax, 80(%rsp)
        mov     208(%rsp), %rax         # G
        mov     %rax, 88(%rsp)

        # Phase 1: E = A * B  (P=ni, Q=nk, R=nj)
        mov     0(%rsp), %r12
        mov     16(%rsp), %r13
        mov     8(%rsp), %r14
        mov     48(%rsp), %rbx
        mov     56(%rsp), %rbp
        mov     40(%rsp), %r15
        MATMUL_BODY

        # Phase 2: F = C * D  (P=nj, Q=nm, R=nl)
        mov     8(%rsp), %r12
        mov     32(%rsp), %r13
        mov     24(%rsp), %r14
        mov     72(%rsp), %rbx
        mov     80(%rsp), %rbp
        mov     64(%rsp), %r15
        MATMUL_BODY

        # Phase 3: G = E * F  (P=ni, Q=nj, R=nl)
        mov     0(%rsp), %r12
        mov     8(%rsp), %r13
        mov     24(%rsp), %r14
        mov     40(%rsp), %rbx
        mov     64(%rsp), %rbp
        mov     88(%rsp), %r15
        MATMUL_BODY

        # Restore and return.
        add     $112, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
