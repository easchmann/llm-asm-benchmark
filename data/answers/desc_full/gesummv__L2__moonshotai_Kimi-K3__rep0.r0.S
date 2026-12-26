    .text
    .globl  gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp (scratch, unused here)
#   r8   = x
#   r9   = y
gesummv:
    test    %rdi, %rdi
    jle     .Lret
    push    %rbx
    push    %r12
    mov     %rdi, %rax
    and     $-4, %rax           # n4 = n rounded down to multiple of 4
    xor     %r10d, %r10d        # i = 0

.Lrow:
    mov     %r10, %r11
    imul    %rdi, %r11          # i*n
    lea     (%rsi,%r11,8), %rbx # row pointer: &A[i][0]
    lea     (%rdx,%r11,8), %r12 # row pointer: &B[i][0]
    xor     %r11d, %r11d        # j = 0
    vxorpd  %ymm4, %ymm4, %ymm4 # partial sums for A row dot x
    vxorpd  %ymm5, %ymm5, %ymm5 # partial sums for B row dot x

# vectorized inner loop, 4 doubles per iteration
.Lvec:
    cmp     %rax, %r11
    jae     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm2    # x[j..j+3]
    vmovupd (%rbx,%r11,8), %ymm3   # A[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r12,%r11,8), %ymm3   # B[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    add     $4, %r11
    jmp     .Lvec
.Lvec_done:

# horizontal reduction: xmm4 = sumA (low lane), xmm5 = sumB (low lane)
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

# scalar tail loop for the remaining (n % 4) columns
.Ltail:
    cmp     %rdi, %r11
    jae     .Ltail_done
    vmovsd  (%r8,%r11,8), %xmm2    # x[j]
    vmulsd  (%rbx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  (%r12,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    inc     %r11
    jmp     .Ltail
.Ltail_done:

# y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)

    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow

    pop     %r12
    pop     %rbx
    vzeroupper
.Lret:
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
