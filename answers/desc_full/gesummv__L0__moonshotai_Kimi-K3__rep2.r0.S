    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n     = %rdi
#   alpha = %xmm0
#   beta  = %xmm1
#   A     = %rsi
#   B     = %rdx
#   tmp   = %rcx
#   x     = %r8
#   y     = %r9

gesummv:
    push    %rbx
    push    %r12

    mov     %rdi, %r12
    and     $-4, %r12               # n4 = n rounded down to multiple of 4

    xor     %r10d, %r10d            # i = 0
.Louter:
    cmp     %rdi, %r10
    jge     .Ldone

    # row base pointers for row i: A + i*n, B + i*n
    mov     %r10, %rbx
    imul    %rdi, %rbx              # rbx = i*n
    lea     (%rsi,%rbx,8), %rax     # rax = &A[i][0]
    lea     (%rdx,%rbx,8), %rbx     # rbx = &B[i][0]

    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator for tmp[i]
    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator for y[i]
    xor     %r11d, %r11d            # j = 0

    # vectorized inner loop: 4 doubles per iteration
.Lvec4:
    cmp     %r12, %r11
    jge     .Lhsum
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rax,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rbx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $4, %r11
    jmp     .Lvec4

    # reduce the two 4-wide accumulators to scalars
.Lhsum:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = sum of tmp products

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3     # xmm3 = sum of y products

    # scalar tail for the remaining n % 4 columns
.Ltail:
    cmp     %rdi, %r11
    jge     .Lfinish
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmovsd  (%rax,%r11,8), %xmm5    # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rbx,%r11,8), %xmm5    # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    inc     %r11
    jmp     .Ltail

.Lfinish:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = dot(A[i], x)
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * y[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i] = alpha*tmp[i] + beta*y[i]

    inc     %r10
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   gesummv, .-gesummv
