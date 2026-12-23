# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx,
#                 x=r8, y=r9
#
# For each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = sum_j B[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*y[i]
#
# Uses AVX (256-bit, 4 doubles per vector) with alternating accumulators
# to reduce dependency chains, plus a scalar tail for n % 4 leftover
# elements. No FMA3, no AVX-512, no calls.

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    push    %rbx
    push    %rbp
    sub     $32, %rsp
    vmovsd  %xmm0, (%rsp)           # save alpha (at 0(%rsp))
    vmovsd  %xmm1, 8(%rsp)          # save beta  (at 8(%rsp))
    mov     %rdi, %rbx              # rbx = n
    xor     %ebp, %ebp              # rbp = i (row index / loop counter)

.Lrowloop:
    cmp     %rbx, %rbp
    jae     .Ldone

    # per-row accumulators
    vxorpd  %ymm4, %ymm4, %ymm4     # accA0 (tmp, even vectors)
    vxorpd  %ymm5, %ymm5, %ymm5     # accA1 (tmp, odd vectors)
    vxorpd  %ymm6, %ymm6, %ymm6     # accB0 (y, even vectors)
    vxorpd  %ymm7, %ymm7, %ymm7     # accB1 (y, odd vectors)
    vxorpd  %ymm12, %ymm12, %ymm12  # scalar tail accumulator for tmp
    vxorpd  %ymm13, %ymm13, %ymm13  # scalar tail accumulator for y
    xor     %r11d, %r11d            # r11 = byte offset j within the row

    # number of full 4-lane vectors in this row
    mov     %rbx, %rax
    and     $-4, %rax
    shr     $2, %rax
    test    %rax, %rax
    jz      .Lscalar

.Lvloop:
    vmovupd (%r8,%r11), %ymm0       # x[j..j+3]
    vmovupd (%rsi,%r11), %ymm1      # A[i][j..j+3]
    vmovupd (%rdx,%r11), %ymm2      # B[i][j..j+3]
    test    $32, %r11               # alternate accumulators
    jnz     .Lodd
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4     # accA0 += A*x
    vmulpd  %ymm2, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6     # accB0 += B*x
    jmp     .Lvecnext
.Lodd:
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5     # accA1 += A*x
    vmulpd  %ymm2, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7     # accB1 += B*x
.Lvecnext:
    add     $32, %r11
    dec     %rax
    jnz     %rip + 0                # placeholder (never executed)
    jnz     .Lvloop

.Lscalar:
    # handle the (n % 4) remainder elements scalar-wise;
    # r11 already holds the correct byte offset (nvectors * 32).
    mov     %rbx, %rax
    and     $3, %rax
    jz      .Lreduce
.Lsloop:
    vmovsd  (%rsi,%r11), %xmm1      # A[i][j]
    vmulsd  (%r8,%r11), %xmm1, %xmm1    # A[i][j] * x[j]
    vaddsd  %xmm1, %xmm12, %xmm12   # tmp_acc += ...
    vmovsd  (%rdx,%r11), %xmm2      # B[i][j]
    vmulsd  (%r8,%r11), %xmm2, %xmm2    # B[i][j] * x[j]
    vaddsd  %xmm2, %xmm13, %xmm13   # y_acc += ...
    add     $8, %r11
    dec     %rax
    jnz     .Lsloop

.Lreduce:
    # horizontal sum of the vector accumulators
    vaddpd          %ymm5, %ymm4, %ymm4
    vaddpd          %ymm7, %ymm6, %ymm6
    vextractf128    $1, %ymm4, %xmm0
    vaddpd          %xmm0, %xmm4, %xmm4
    vextractf128    $1, %ymm6, %xmm1
    vaddpd          %xmm1, %xmm6, %xmm6
    vunpckhpd       %xmm4, %xmm4, %xmm0
    vaddsd          %xmm0, %xmm4, %xmm4     # xmm4 = sum(A-row*x) + scalar acc
    vunpckhpd       %xmm6, %xmm6, %xmm1
    vaddsd          %xmm1, %xmm6, %xmm6     # xmm6 = sum(B-row*x) + scalar acc
    vaddsd          %xmm12, %xmm4, %xmm4
    vaddsd          %xmm13, %xmm6, %xmm6

    # tmp[i] = dot product result
    vmovsd  %xmm4, (%rcx)

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd  (%rsp), %xmm4, %xmm0    # alpha * tmp[i]
    vmulsd  8(%rsp), %xmm6, %xmm1   # beta  * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    # advance row pointers and element pointers
    add     $8, %rcx
    add     $8, %r9
    lea     (%rsi,%rbx,8), %rsi     # next row of A
    lea     (%rdx,%rbx,8), %rdx     # next row of B
    inc     %rbp
    jmp     .Lrowloop

.Ldone:
    add     $32, %rsp
    pop     %rbp
    pop     %rbx
    ret
    .size gesummv, .-gesummv
