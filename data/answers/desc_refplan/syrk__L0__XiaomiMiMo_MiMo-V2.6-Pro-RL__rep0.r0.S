        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64:  n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1,
#                  C = %rdx, A = %rcx
#
# Register allocation
#   %rdi  n                     (kept, used as the row step of C)
#   %rsi  8*m  (byte length of one row of A: tail bound / row step of A)
#   %rbx  8*m & ~31 = 8*(m & ~3)  (end offset of the vector part)   [saved]
#   %rcx  A base
#   %rdx  i
#   %r9   &C[i][0]
#   %r8   &A[i][0]
#   %r10  &A[j][0]
#   %r11  j
#   %rax  scratch: byte offset of k, then &C[i][j]
#   %xmm0 alpha, %xmm1 beta, %ymm2 accumulator, %ymm3/%xmm3 temp
#
# Row offsets are kept as byte offsets (k*8), so the only derived
# constants needed are 8*m and 8*m & ~31; the row step of C is taken
# directly from %rdi with a scaled lea, so no extra register is needed.
#
syrk:
        pushq   %rbx

        shlq    $3, %rsi                # %rsi = 8*m
        movq    %rsi, %rbx
        andq    $-32, %rbx              # vector part ends at 8*(m & ~3)

        movq    %rdx, %r9               # %r9 -> C[i][0]
        xorl    %edx, %edx              # i = 0
        movq    %rcx, %r8               # %r8 -> A[i][0]

.Lrow:                                  # for (i = 0; i < n; ++i)
        movq    %rcx, %r10              # %r10 -> A[0][0]  (j starts at 0)
        xorl    %r11d, %r11d            # j = 0

.Lcol:                                  # for (j = 0; j <= i; ++j)
        # ---- dot = sum_k A[i][k] * A[j][k] -----------------------------
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax              # byte offset of k

.Lvec:                                  # four doubles per iteration
        cmpq    %rbx, %rax
        jge     .Lvec_done
        vmovupd (%r8,%rax), %ymm3
        vmulpd  (%r10,%rax), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $32, %rax
        jmp     .Lvec

.Lvec_done:                             # horizontal sum of the four lanes
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     # [b0+b2, b1+b3]
        vpermilpd $1, %xmm2, %xmm3      # swap the two halves
        vaddpd  %xmm3, %xmm2, %xmm2     # both lanes hold the total

.Lscal:                                 # scalar tail, if any
        cmpq    %rsi, %rax
        jge     .Lscal_done
        vmovsd  (%r8,%rax), %xmm3
        vmulsd  (%r10,%rax), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rax
        jmp     .Lscal

.Lscal_done:
        # ---- C[i][j] = beta*C[i][j] + alpha*dot ------------------------
        leaq    (%r9,%r11,8), %rax      # &C[i][j]
        vmulsd  %xmm2, %xmm0, %xmm3     # xmm3 = alpha * dot
        vmovsd  (%rax), %xmm2           # xmm2 = C[i][j]
        vmulsd  %xmm2, %xmm1, %xmm2     # xmm2 = beta * C[i][j]
        vaddsd  %xmm3, %xmm2, %xmm2     # xmm2 = beta*C[i][j] + alpha*dot
        vmovsd  %xmm2, (%rax)

        addq    %rsi, %r10              # next row of A (j)
        addq    $1, %r11
        cmpq    %rdx, %r11              # j <= i ?
        jle     .Lcol

        leaq    (%r9,%rdi,8), %r9       # next row of C  (+ 8*n)
        addq    %rsi, %r8               # next row of A  (+ 8*m)
        addq    $1, %rdx
        cmpq    %rdi, %rdx              # i < n ?
        jl      .Lrow

        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
