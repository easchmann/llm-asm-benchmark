    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    pushq   %rbx
    movq    %rdi, %r10
    shlq    $3, %r10                  # r10 = 8*n: row stride / inner-loop end
    movq    %r10, %rbx
    andq    $-32, %rbx                # rbx = 8*(n & ~3): vector-loop bound
    xorl    %eax, %eax                # i = 0

    testq   %rdi, %rdi
    jle     .Ldone                    # defensive; n >= 1 per contract

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2       # A dot-product accumulator
    vxorpd  %ymm3, %ymm3, %ymm3       # B dot-product accumulator
    xorl    %r11d, %r11d              # byte offset j*8 = 0

    # --- vector inner loop: 4 doubles per iteration ---
    cmpq    %rbx, %r11
    jae     .Lreduce
.Lvec:
    vmovupd (%r8,%r11), %ymm4         # x[j..j+3]
    vmulpd  (%rsi,%r11), %ymm4, %ymm5 # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11), %ymm4, %ymm5 # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $32, %r11
    cmpq    %rbx, %r11
    jb      .Lvec

    # --- horizontal reductions to scalar sums ---
.Lreduce:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2       # xmm2[0] = vector sum for A

    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3       # xmm3[0] = vector sum for B

    # --- scalar remainder loop: at most 3 iterations ---
    cmpq    %r10, %r11
    jae     .Lfinish
.Lscalar:
    vmovsd  (%r8,%r11), %xmm4         # x[j]
    vmulsd  (%rsi,%r11), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $8, %r11
    cmpq    %r10, %r11
    jb      .Lscalar

    # --- per-row completion ---
.Lfinish:
    vmovsd  %xmm2, (%rcx,%rax,8)      # tmp[i] = sumA (unscaled)
    vmulsd  %xmm2, %xmm0, %xmm4       # alpha * sumA
    vmulsd  %xmm3, %xmm1, %xmm5       # beta  * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%rax,8)       # y[i] = alpha*sumA + beta*sumB

    addq    %r10, %rsi                # advance to next row of A
    addq    %r10, %rdx                # advance to next row of B
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Louter

.Ldone:
    popq    %rbx
    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
