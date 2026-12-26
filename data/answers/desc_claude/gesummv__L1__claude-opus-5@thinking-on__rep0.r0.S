    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp
#   r8   = x
#   r9   = y
#
# Register use inside the function:
#   rdi = n            rbx = row stride in bytes (n*8)
#   rax = &A[i][0]     r11 = &B[i][0]
#   r10 = i            rsi = j
#   rdx = scratch loop bound
#   xmm0 = alpha, xmm1 = beta
#   ymm2,ymm3 = accumulators for A*x ; ymm4,ymm5 = accumulators for B*x
#   ymm6..ymm9 = temporaries

gesummv:
    push    %rbx
    test    %rdi, %rdi
    jle     .Lend

    mov     %rdi, %rbx
    shl     $3, %rbx                 # stride = n*8 bytes
    mov     %rsi, %rax               # A row pointer
    mov     %rdx, %r11               # B row pointer
    xor     %r10, %r10               # i = 0

.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2      # also zeroes upper lanes of ymm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    xor     %rsi, %rsi               # j = 0

    # ---- main loop: 8 doubles per iteration ----
    mov     %rdi, %rdx
    sub     $8, %rdx                 # n - 8
    cmp     %rdx, %rsi
    jg      .Lafter8
.Lloop8:
    vmovupd (%r8,%rsi,8), %ymm6
    vmovupd 32(%r8,%rsi,8), %ymm7

    vmovupd (%rax,%rsi,8), %ymm8
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd 32(%rax,%rsi,8), %ymm8
    vmulpd  %ymm7, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3

    vmovupd (%r11,%rsi,8), %ymm9
    vmulpd  %ymm6, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    vmovupd 32(%r11,%rsi,8), %ymm9
    vmulpd  %ymm7, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5

    add     $8, %rsi
    cmp     %rdx, %rsi
    jle     .Lloop8

.Lafter8:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    # ---- 4-double loop ----
    mov     %rdi, %rdx
    sub     $4, %rdx                 # n - 4
    cmp     %rdx, %rsi
    jg      .Lhsum
.Lloop4:
    vmovupd (%r8,%rsi,8), %ymm6
    vmovupd (%rax,%rsi,8), %ymm8
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd (%r11,%rsi,8), %ymm9
    vmulpd  %ymm6, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    add     $4, %rsi
    cmp     %rdx, %rsi
    jle     .Lloop4

.Lhsum:
    # horizontal reduction of ymm2 and ymm4 into xmm2 / xmm4 (scalar)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4

    # ---- scalar tail ----
    cmp     %rdi, %rsi
    jge     .Lstore
.Lloop1:
    vmovsd  (%r8,%rsi,8), %xmm6
    vmovsd  (%rax,%rsi,8), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    vmovsd  (%r11,%rsi,8), %xmm9
    vmulsd  %xmm6, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    add     $1, %rsi
    cmp     %rdi, %rsi
    jl      .Lloop1

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)     # tmp[i] = sum A[i][j]*x[j]
    vmulsd  %xmm0, %xmm2, %xmm2      # alpha * tmp[i]
    vmulsd  %xmm1, %xmm4, %xmm4      # beta  * (B row dot x)
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)      # y[i]

    add     %rbx, %rax
    add     %rbx, %r11
    add     $1, %r10
    cmp     %rdi, %r10
    jl      .Lrow

    vzeroupper
.Lend:
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
