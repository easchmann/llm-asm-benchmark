        .text
        .globl  trmm
        .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   m   -> rdi
#   n   -> rsi
#   alpha -> xmm0
#   A   -> rdx
#   B   -> rcx
#
# Computes B = alpha * A^T * B, where A is unit lower triangular (only
# strictly-below-diagonal entries of A are meaningful; diagonal is 1,
# above-diagonal entries are ignored).
#
# For row i (processed in increasing order, 0..m-1):
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
# Since rows > i of B are still original when row i is processed (we go
# in increasing order), the accumulation can be done in place.

trmm:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12      # m
        mov     %rsi, %r13      # n
        mov     %rdx, %r14      # A
        mov     %rcx, %r15      # B

        vbroadcastsd %xmm0, %ymm0   # ymm0 = {alpha,alpha,alpha,alpha}

        xor     %rbx, %rbx          # i = 0

.Louter_loop:
        cmp     %r12, %rbx
        jge     .Ldone

        # r10 = &B[i*n]  (row i base pointer, fixed for this i)
        mov     %rbx, %rdx
        imul    %r13, %rdx
        lea     (%r15,%rdx,8), %r10

        lea     1(%rbx), %rax        # k = i+1
        cmp     %r12, %rax
        jge     .Ldo_scale           # no k's left -> just scale row i

        # r8 = &A[k*m + i]
        mov     %rax, %rcx
        imul    %r12, %rcx
        add     %rbx, %rcx
        lea     (%r14,%rcx,8), %r8

        # r9 = &B[k*n]
        mov     %rax, %rdx
        imul    %r13, %rdx
        lea     (%r15,%rdx,8), %r9

        mov     %rax, %r11           # r11 = k

.Lk_loop:
        cmp     %r12, %r11
        jge     .Ldo_scale

        vmovsd  (%r8), %xmm2
        vbroadcastsd %xmm2, %ymm2    # ymm2 = {a,a,a,a}, a = A[k][i]

        xor     %rsi, %rsi           # j = 0

.Linner_vec:
        lea     4(%rsi), %rax
        cmp     %r13, %rax
        jg      .Linner_scalar

        vmovupd (%r10,%rsi,8), %ymm3     # B[i][j..j+3]
        vmovupd (%r9,%rsi,8), %ymm4      # B[k][j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm5      # ymm5 = B[k]*a
        vaddpd  %ymm5, %ymm3, %ymm3      # ymm3 += ymm5
        vmovupd %ymm3, (%r10,%rsi,8)

        add     $4, %rsi
        jmp     .Linner_vec

.Linner_scalar:
        cmp     %r13, %rsi
        jge     .Linner_done

        vmovsd  (%r10,%rsi,8), %xmm3
        vmovsd  (%r9,%rsi,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%rsi,8)

        inc     %rsi
        jmp     .Linner_scalar

.Linner_done:
        lea     (%r8,%r12,8), %r8       # advance A pointer by m (next row)
        lea     (%r9,%r13,8), %r9       # advance B pointer by n (next row)
        inc     %r11
        jmp     .Lk_loop

.Ldo_scale:
        xor     %rsi, %rsi

.Lscale_vec:
        lea     4(%rsi), %rax
        cmp     %r13, %rax
        jg      .Lscale_scalar

        vmovupd (%r10,%rsi,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r10,%rsi,8)

        add     $4, %rsi
        jmp     .Lscale_vec

.Lscale_scalar:
        cmp     %r13, %rsi
        jge     .Lscale_done

        vmovsd  (%r10,%rsi,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%rsi,8)

        inc     %rsi
        jmp     .Lscale_scalar

.Lscale_done:
        inc     %rbx
        jmp     .Louter_loop

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   trmm, .-trmm
