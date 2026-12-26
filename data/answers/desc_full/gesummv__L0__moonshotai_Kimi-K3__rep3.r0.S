    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V:  rdi = n, xmm0 = alpha, xmm1 = beta,
#            rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    vmovapd %xmm0, %xmm14         # xmm14 = alpha
    vmovapd %xmm1, %xmm15         # xmm15 = beta

    testq   %rdi, %rdi
    jle     .Ldone                # (n >= 1 per contract; safety)

    movq    %rdi, %rax
    andq    $-4, %rax             # rax = n rounded down to multiple of 4
    xorl    %r10d, %r10d          # r10 = i

    .p2align 4
.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0   # tmp accumulator (4 lanes)
    vxorpd  %ymm1, %ymm1, %ymm1   # y accumulator   (4 lanes)
    xorl    %r11d, %r11d          # r11 = j

    # --- vectorized inner loop: 4 doubles per iteration ---
.Lvec:
    cmpq    %rax, %r11
    jge     .Lvecend
    vmovupd (%r8,%r11,8), %ymm2   # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm3  # A[i*n + j .. +3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0   # tmp_acc += A*x
    vmovupd (%rdx,%r11,8), %ymm4  # B[i*n + j .. +3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1   # y_acc += B*x
    addq    $4, %r11
    jmp     .Lvec
.Lvecend:

    # --- horizontal reduction of the accumulators ---
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   # xmm0 = sum of tmp lanes

    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1   # xmm1 = sum of y lanes

    # --- scalar tail (handles n % 4 remaining elements) ---
.Ltail:
    cmpq    %rdi, %r11
    jge     .Ltailend
    vmovsd  (%r8,%r11,8), %xmm2   # x[j]
    vmulsd  (%rsi,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0   # tmp_acc += A[i*n+j]*x[j]
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1   # y_acc += B[i*n+j]*x[j]
    incq    %r11
    jmp     .Ltail
.Ltailend:

    # tmp[i] = tmp_acc
    vmovsd  %xmm0, (%rcx,%r10,8)

    # y[i] = alpha*tmp[i] + beta*y_acc
    vmulsd  %xmm14, %xmm0, %xmm2  # alpha * tmp
    vmulsd  %xmm15, %xmm1, %xmm3  # beta  * y
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    # advance A and B row pointers to the next row
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

.Ldone:
    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
