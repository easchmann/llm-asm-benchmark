# syrk - C = beta*C + alpha*A*A^T, lower triangle (including diagonal) only
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64: n = rdi, m = rsi, alpha = xmm0, beta = xmm1,
#                 C = rdx, A = rcx
#
# Register usage:
#   rdi : n
#   rsi : m
#   rbx : m & ~3   (callee-saved)
#   rdx : row index i
#   r9  : current row of C
#   r8  : row i of A
#   r10 : row j of A
#   r11 : column index j
#   rax : index k
#   xmm0 : alpha
#   xmm1 : beta
#   ymm2 : vector accumulator / final scalar dot product
#   xmm3, xmm4 : temporaries

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push    %rbx
    mov     %rsi, %rbx              # rbx = m
    and     $-4, %rbx               # rbx = m & ~3 (length of vectorized part)

    mov     %rdx, %r9               # r9 = C (current row of C)
    mov     %rcx, %r8               # r8 = A (row i of A)
    xor     %edx, %edx              # i = 0

.Louter:                            # loop over rows i of C
    xor     %r11d, %r11d            # j = 0
    mov     %rcx, %r10              # r10 = A (row j of A)

.Ljloop:                            # loop over j = 0 .. i
    # ---- dot product d = sum_k A[i][k]*A[j][k], vector part ----
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator = 0
    xor     %eax, %eax              # k = 0
.Lvec:
    cmp     %rbx, %rax
    jae     .Lvecdone               # k >= m&~3 -> done
    vmovupd (%r8,%rax,8), %ymm3     # A[i][k .. k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    jmp     .Lvec
.Lvecdone:
    # horizontal reduction of the four lanes
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = lanes 2,3
    vaddpd  %xmm3, %xmm2, %xmm3     # xmm3 = [a0+a2, a1+a3]
    vhaddpd %xmm3, %xmm3, %xmm2     # xmm2 = [a0+a1+a2+a3, ...] (low lane = d)

    # ---- scalar tail k = (m&~3) .. m-1 ----
    vxorpd  %xmm4, %xmm4, %xmm4
    mov     %rbx, %rax
.Lscal:
    cmp     %rsi, %rax
    jae     .Lscaldone              # k >= m -> done
    vmovsd  (%r8,%rax,8), %xmm3     # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    inc     %rax
    jmp     .Lscal
.Lscaldone:
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 (low) = d

    # ---- C[i][j] = beta * C[i][j] + alpha * d ----
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
    vmovsd  (%r9,%r11,8), %xmm3     # C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)     # store back

    lea     (%r10,%rsi,8), %r10     # next row of A (row j+1)
    inc     %r11
    cmp     %rdx, %r11
    jbe     .Ljloop                 # while j <= i

    lea     (%r9,%rdi,8), %r9       # next row of C
    lea     (%r8,%rsi,8), %r8       # next row of A (row i+1)
    inc     %rdx
    cmp     %rdi, %rdx
    jb      .Louter                 # while i < n

    pop     %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
