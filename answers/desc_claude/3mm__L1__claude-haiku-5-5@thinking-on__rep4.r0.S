# mm3: E = A*B, F = C*D, G = E*F  (row-major, double precision)
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Uses only SSE2 scalar double instructions and integer instructions.
# Makes no calls.

        .text
        .globl  mm3
        .type   mm3, @function

# Generic row-major matrix product:
#   R[i][j] = sum_{k=0}^{r-1} X[i][k] * Y[k][j]
#   X is p x r, Y is r x q, R is p x q
# Arguments are passed as offsets into the local frame (rsp-relative):
#   pofs, qofs, rofs : sizes p, q, r
#   xofs, yofs, rsofs: base pointers X, Y, R
#
# Register use inside the macro:
#   rbx = p, rbp = q, r12 = r, r13 = X, r14 = Y, r15 = R
#   r8  = q*8 (byte stride of a column of Y)
#   rax = i, rcx = j, rdx = k counter
#   r10 = X + i*r (row of X), r11 = R + i*q (row of R)
#   rsi = X pointer walking along row i, rdi = Y pointer walking down column j
#   xmm0 = accumulator, xmm1 = temporary product
        .macro MATMUL tag, pofs, qofs, rofs, xofs, yofs, rsofs
        mov     \pofs(%rsp), %rbx
        mov     \qofs(%rsp), %rbp
        mov     \rofs(%rsp), %r12
        mov     \xofs(%rsp), %r13
        mov     \yofs(%rsp), %r14
        mov     \rsofs(%rsp), %r15
        mov     %rbp, %r8
        shl     $3, %r8
        xor     %eax, %eax
.L\tag\()_i:
        cmp     %rbx, %rax
        jge     .L\tag\()_done
        mov     %rax, %r10
        imul    %r12, %r10
        lea     (%r13,%r10,8), %r10
        mov     %rax, %r11
        imul    %rbp, %r11
        lea     (%r15,%r11,8), %r11
        xor     %ecx, %ecx
.L\tag\()_j:
        cmp     %rbp, %rcx
        jge     .L\tag\()_jend
        lea     (%r14,%rcx,8), %rdi
        mov     %r10, %rsi
        xorpd   %xmm0, %xmm0
        mov     %r12, %rdx
.L\tag\()_k:
        movsd   (%rsi), %xmm1
        mulsd   (%rdi), %xmm1
        addsd   %xmm1, %xmm0
        add     $8, %rsi
        add     %r8, %rdi
        dec     %rdx
        jnz     .L\tag\()_k
        movsd   %xmm0, (%r11,%rcx,8)
        inc     %rcx
        jmp     .L\tag\()_j
.L\tag\()_jend:
        inc     %rax
        jmp     .L\tag\()_i
.L\tag\()_done:
        .endm

mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        # Local frame layout:
        #   0:ni  8:nj  16:nk  24:nl  32:nm  40:E
        #   48:A  56:B  64:F   72:C   80:D   88:G
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)

        # Stack arguments 7..12 (A, B, F, C, D, G) are at rsp+152 .. rsp+192
        mov     152(%rsp), %r10
        mov     %r10, 48(%rsp)
        mov     160(%rsp), %r10
        mov     %r10, 56(%rsp)
        mov     168(%rsp), %r10
        mov     %r10, 64(%rsp)
        mov     176(%rsp), %r10
        mov     %r10, 72(%rsp)
        mov     184(%rsp), %r10
        mov     %r10, 80(%rsp)
        mov     192(%rsp), %r10
        mov     %r10, 88(%rsp)

        # Stage 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
        MATMUL  s1, 0, 8, 16, 48, 56, 40

        # Stage 2: F[nj x nl] = C[nj x nm] * D[nm x nl]
        MATMUL  s2, 8, 24, 32, 72, 80, 64

        # Stage 3: G[ni x nl] = E[ni x nj] * F[nj x nl]
        MATMUL  s3, 0, 24, 8, 40, 64, 88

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
