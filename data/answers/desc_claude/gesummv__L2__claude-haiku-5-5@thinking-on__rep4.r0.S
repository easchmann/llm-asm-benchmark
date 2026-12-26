# gesummv.S
# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
# For each row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])
# Uses AVX (4-wide vectors, no FMA) with a scalar tail loop. No calls are made.

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push    %r12

    vmovapd %xmm0, %xmm14              # keep alpha (xmm0 is overwritten by ymm0 use)
    vmovapd %xmm1, %xmm15              # keep beta

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rsi, %r10                 # r10 = A row pointer (starts at row 0)
    mov     %rdx, %r11                 # r11 = B row pointer (starts at row 0)
    mov     %rdi, %rsi
    shl     $3, %rsi                   # rsi = row stride in bytes (n*8)

    xor     %eax, %eax                 # i = 0
.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0        # vector accumulator for A*x
    vxorpd  %ymm1, %ymm1, %ymm1        # vector accumulator for B*x

    xor     %edx, %edx                 # j = 0
.Lvec:
    lea     4(%rdx), %r12
    cmp     %rdi, %r12
    jg      .Lvec_done                 # if j+4 > n, leave vector loop
    vmovupd (%r8,%rdx,8), %ymm2        # x[j..j+3]
    vmovupd (%r10,%rdx,8), %ymm3       # A[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r11,%rdx,8), %ymm4       # B[i][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    mov     %r12, %rdx
    jmp     .Lvec
.Lvec_done:

    # Horizontal reduction of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Horizontal reduction of ymm1 -> xmm1[0]
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Scalar tail: j = rdx .. n-1
.Ltail:
    cmp     %rdi, %rdx
    jge     .Ltail_done
    vmovsd  (%r8,%rdx,8), %xmm2        # x[j]
    vmovsd  (%r10,%rdx,8), %xmm3       # A[i][j]
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%r11,%rdx,8), %xmm4       # B[i][j]
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    inc     %rdx
    jmp     .Ltail
.Ltail_done:

    # tmp[i] = A x ; y[i] = alpha*tmp[i] + beta*(B x)
    vmovsd  %xmm0, (%rcx,%rax,8)
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    # advance to next row
    add     %rsi, %r10
    add     %rsi, %r11
    inc     %rax
    cmp     %rdi, %rax
    jl      .Louter

.Ldone:
    vzeroupper
    pop     %r12
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
