        .text
        .globl  gesummv
        .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64: rdi = n, xmm0 = alpha, xmm1 = beta,
#                 rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
        xorl    %r10d, %r10d            # i = 0
        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n & ~3  (vector part length)

.Louter:
        cmpq    %rdi, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2     # sA = 0
        vxorpd  %ymm3, %ymm3, %ymm3     # sB = 0

        xorl    %r11d, %r11d            # j = 0
        testq   %rax, %rax
        je      .Lreduce

# ---- vector part: 4 columns at a time ---------------------------------
.Lvec:
        vmovupd (%r8, %r11, 8), %ymm4   # x[j..j+3]
        vmovupd (%rsi, %r11, 8), %ymm5  # A[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx, %r11, 8), %ymm5  # B[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

# ---- horizontal reduction of ymm2/ymm3 --------------------------------
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4   # upper 128 lanes of sA
        vaddpd  %xmm4, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm4      # swap the two doubles
        vaddpd  %xmm4, %xmm2, %xmm2     # total A-sum in both lanes

        vextractf128 $1, %ymm3, %xmm5   # upper 128 lanes of sB
        vaddpd  %xmm5, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3     # total B-sum in both lanes

# ---- scalar tail ------------------------------------------------------
        cmpq    %rdi, %r11
        jge     .Lstore
.Lsc:
        vmovsd  (%rsi, %r11, 8), %xmm4  # A[i][j]
        vmovsd  (%r8, %r11, 8), %xmm5   # x[j]
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  (%rdx, %r11, 8), %xmm4  # B[i][j]
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lsc

# ---- store results ----------------------------------------------------
.Lstore:
        vmovsd  %xmm2, (%rcx, %r10, 8)  # tmp[i] = sum(A[i][*] * x[*])

        vmulsd  %xmm0, %xmm2, %xmm4     # alpha * A-sum
        vmulsd  %xmm1, %xmm3, %xmm5     # beta  * B-sum
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9, %r10, 8)   # y[i]

        leaq    (%rsi, %rdi, 8), %rsi   # advance to next row of A
        leaq    (%rdx, %rdi, 8), %rdx   # advance to next row of B
        incq    %r10
        jmp     .Louter

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
