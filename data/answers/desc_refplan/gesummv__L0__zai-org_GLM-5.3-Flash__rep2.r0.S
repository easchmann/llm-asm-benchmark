# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n     -> rdi        tmp   -> rcx
#   alpha -> xmm0       x     -> r8
#   beta  -> xmm1       y     -> r9
#
# Internals:
#   rsi, rdx : current row of A, B (advance by 8*n per row)
#   rax      : n & ~3  (vector portion count)
#   r10      : row index i
#   r11      : column index j
#   ymm2     : accumulator for A row sums
#   ymm3     : accumulator for B row sums
#   ymm4/ymm5: temporaries

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        mov     %rdi, %rax              # rax = n (will become n & ~3)
        and     $-4, %rax               # rax = n & ~3  (vector element count)
        xor     %r10d, %r10d            # i = 0

.Louter:
        vxorpd  %ymm2, %ymm2, %ymm2     # A-accumulator = 0
        vxorpd  %ymm3, %ymm3, %ymm3     # B-accumulator = 0
        xor     %r11d, %r11d            # j = 0

        test    %rax, %rax              # any full 4-element blocks?
        je      .Lscalar

.Lvec:                                  # vector part: j in [0, rax)
        vmovupd (%r8,%r11,8), %ymm4    # x[j..j+3]
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2    # accA += A[i][j..j+3] * x[j..j+3]
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3    # accB += B[i][j..j+3] * x[j..j+3]
        add     $4, %r11
        cmp     %rax, %r11
        jb      .Lvec

.Lscalar:                               # reduce 4-lane sums to scalars
        vextractf128 $1, %ymm2, %xmm4
        vaddpd   %xmm4, %xmm2, %xmm2   # low pairs summed in lanes 0/1
        vhaddpd  %xmm2, %xmm2, %xmm2   # full sum broadcast to both lanes
        vextractf128 $1, %ymm3, %xmm4
        vaddpd   %xmm4, %xmm3, %xmm3
        vhaddpd  %xmm3, %xmm3, %xmm3

.Ltail:                                 # scalar part: j in [rax, n)
        cmp     %rdi, %r11
        jae     .Ldone
        vmovsd  (%rsi,%r11,8), %xmm4
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2    # accA += A[i][j] * x[j]
        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  (%r8,%r11,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3    # accB += B[i][j] * x[j]
        inc     %r11
        jmp     .Ltail

.Ldone:
        vmovsd  %xmm2, (%rcx)          # tmp[i] = A-sum
        vmulsd  %xmm0, %xmm2, %xmm2    # alpha * A-sum
        vmulsd  %xmm1, %xmm3, %xmm3    # beta  * B-sum
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)           # y[i] = alpha*A-sum + beta*B-sum

        add     $8, %rcx               # next tmp element
        add     $8, %r9                # next y element
        lea     (%rsi,%rdi,8), %rsi    # advance A row pointer by 8*n bytes
        lea     (%rdx,%rdi,8), %rdx    # advance B row pointer by 8*n bytes

        inc     %r10
        cmp     %rdi, %r10
        jb      .Louter

        vzeroupper
        ret
        .size   gesummv, .-gesummv
