# mm3: G = (A*B) * (C*D) computed as E = A*B, F = C*D, G = E*F
# x86-64 GNU as, AT&T syntax, System V ABI. Scalar SSE2 (no AVX-512, no external calls).
#
# Arguments:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   8(%rsp)=A, 16=B, 24=F, 32=C, 40=D, 48=G   (at entry)
#
# Each product uses the same generic loop nest with these register roles:
#   rdi = row count (p)        rsi = column count (r)     rdx = inner count (q)
#   r10 = r*8  (Y row stride)  r11 = q*8  (X row stride)
#   rax = X row pointer        r9  = Z row pointer
#   rcx = Y column pointer     r8  = Y element pointer    (advances by r10)
#   rbx = j                    r12 = k                    r13 = i
# Accumulation order matches the reference (k = 0..q-1, starting from 0.0).

        .text
        .globl  mm3
        .type   mm3, @function

mm3:
        # Save callee-saved registers used: rbx, r12, r13
        push    %rbx
        push    %r12
        push    %r13
        sub     $48, %rsp               # local frame for scalar args

        # Frame layout:
        #   0: ni   8: nj   16: nk   24: nl   32: nm   40: E
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)

        # Pointer args now at (after 72 bytes of pushes/frame):
        #   A=80  B=88  F=96  C=104  D=112  G=120

        # ---------------------------------------------------------------
        # Step 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
        # ---------------------------------------------------------------
        mov     0(%rsp), %rdi           # p = ni
        mov     8(%rsp), %rsi          # r = nj
        mov     16(%rsp), %rdx         # q = nk
        mov     %rsi, %r10
        shl     $3, %r10               # r10 = nj*8
        mov     %rdx, %r11
        shl     $3, %r11               # r11 = nk*8
        mov     80(%rsp), %rax         # X = A
        mov     40(%rsp), %r9          # Z = E
        xor     %r13d, %r13d           # i = 0
.Lm1_i:
        mov     88(%rsp), %rcx         # Y column pointer = B
        xor     %ebx, %ebx             # j = 0
.Lm1_j:
        xorpd   %xmm0, %xmm0           # acc = 0.0
        mov     %rcx, %r8              # yp = Y + j
        xor     %r12d, %r12d           # k = 0
.Lm1_k:
        movsd   (%rax,%r12,8), %xmm1   # X[i*q + k]
        mulsd   (%r8), %xmm1           # * Y[k*r + j]
        addsd   %xmm1, %xmm0
        add     %r10, %r8              # next row of Y
        inc     %r12
        cmp     %rdx, %r12
        jl      .Lm1_k
        movsd   %xmm0, (%r9,%rbx,8)    # Z[i*r + j]
        add     $8, %rcx
        inc     %rbx
        cmp     %rsi, %rbx
        jl      .Lm1_j
        add     %r11, %rax             # next X row
        add     %r10, %r9              # next Z row
        inc     %r13
        cmp     %rdi, %r13
        jl      .Lm1_i

        # ---------------------------------------------------------------
        # Step 2: F[nj x nl] = C[nj x nm] * D[nm x nl]
        # ---------------------------------------------------------------
        mov     8(%rsp), %rdi          # p = nj
        mov     24(%rsp), %rsi         # r = nl
        mov     32(%rsp), %rdx         # q = nm
        mov     %rsi, %r10
        shl     $3, %r10               # r10 = nl*8
        mov     %rdx, %r11
        shl     $3, %r11               # r11 = nm*8
        mov     104(%rsp), %rax        # X = C
        mov     96(%rsp), %r9          # Z = F
        xor     %r13d, %r13d           # i = 0
.Lm2_i:
        mov     112(%rsp), %rcx        # Y column pointer = D
        xor     %ebx, %ebx             # j = 0
.Lm2_j:
        xorpd   %xmm0, %xmm0
        mov     %rcx, %r8
        xor     %r12d, %r12d           # k = 0
.Lm2_k:
        movsd   (%rax,%r12,8), %xmm1
        mulsd   (%r8), %xmm1
        addsd   %xmm1, %xmm0
        add     %r10, %r8
        inc     %r12
        cmp     %rdx, %r12
        jl      .Lm2_k
        movsd   %xmm0, (%r9,%rbx,8)
        add     $8, %rcx
        inc     %rbx
        cmp     %rsi, %rbx
        jl      .Lm2_j
        add     %r11, %rax
        add     %r10, %r9
        inc     %r13
        cmp     %rdi, %r13
        jl      .Lm2_i

        # ---------------------------------------------------------------
        # Step 3: G[ni x nl] = E[ni x nj] * F[nj x nl]
        # ---------------------------------------------------------------
        mov     0(%rsp), %rdi          # p = ni
        mov     24(%rsp), %rsi         # r = nl
        mov     8(%rsp), %rdx          # q = nj
        mov     %rsi, %r10
        shl     $3, %r10               # r10 = nl*8
        mov     %rdx, %r11
        shl     $3, %r11               # r11 = nj*8
        mov     40(%rsp), %rax         # X = E
        mov     120(%rsp), %r9         # Z = G
        xor     %r13d, %r13d           # i = 0
.Lm3_i:
        mov     96(%rsp), %rcx         # Y column pointer = F
        xor     %ebx, %ebx             # j = 0
.Lm3_j:
        xorpd   %xmm0, %xmm0
        mov     %rcx, %r8
        xor     %r12d, %r12d           # k = 0
.Lm3_k:
        movsd   (%rax,%r12,8), %xmm1
        mulsd   (%r8), %xmm1
        addsd   %xmm1, %xmm0
        add     %r10, %r8
        inc     %r12
        cmp     %rdx, %r12
        jl      .Lm3_k
        movsd   %xmm0, (%r9,%rbx,8)
        add     $8, %rcx
        inc     %rbx
        cmp     %rsi, %rbx
        jl      .Lm3_j
        add     %r11, %rax
        add     %r10, %r9
        inc     %r13
        cmp     %rdi, %r13
        jl      .Lm3_i

        # Epilogue
        add     $48, %rsp
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
