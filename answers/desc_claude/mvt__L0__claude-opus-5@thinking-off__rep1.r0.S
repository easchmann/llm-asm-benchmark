    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10          # r10 = n
    shl     $3, %r10            # r10 = n*8  (row stride in bytes)

    xor     %r11, %r11          # r11 = i (row index)
    mov     %r9, %r12           # r12 = &A[i*n]

.Lrow:
    # ---------------------------------------------------------------
    # Row i:  acc = sum_j A[i][j]*y_1[j]        -> added to x1[i]
    #         x2[j] += A[i][j]*y_2[i]  for all j
    # ---------------------------------------------------------------
    vxorpd  %xmm0, %xmm0, %xmm0     # acc0 (ymm0 lanes)
    vxorpd  %xmm1, %xmm1, %xmm1     # acc1
    vxorpd  %xmm2, %xmm2, %xmm2     # acc2
    vxorpd  %xmm3, %xmm3, %xmm3     # acc3

    vbroadcastsd (%r8,%r11,8), %ymm4    # ymm4 = y_2[i] (splat)

    xor     %rbx, %rbx              # j = 0

    mov     %rdi, %r13
    and     $-16, %r13              # r13 = n rounded down to mult of 16
    jz      .Lmain8_check

.Lmain16:
    vmovupd   0(%r12,%rbx,8), %ymm5
    vmovupd  32(%r12,%rbx,8), %ymm6
    vmovupd  64(%r12,%rbx,8), %ymm7
    vmovupd  96(%r12,%rbx,8), %ymm8

    # dot-product part: acc += A_row * y_1
    vmulpd    0(%rcx,%rbx,8), %ymm5, %ymm9
    vaddpd    %ymm9,  %ymm0, %ymm0
    vmulpd   32(%rcx,%rbx,8), %ymm6, %ymm10
    vaddpd    %ymm10, %ymm1, %ymm1
    vmulpd   64(%rcx,%rbx,8), %ymm7, %ymm11
    vaddpd    %ymm11, %ymm2, %ymm2
    vmulpd   96(%rcx,%rbx,8), %ymm8, %ymm12
    vaddpd    %ymm12, %ymm3, %ymm3

    # axpy part: x2 += A_row * y_2[i]
    vmulpd    %ymm4, %ymm5, %ymm5
    vmulpd    %ymm4, %ymm6, %ymm6
    vmulpd    %ymm4, %ymm7, %ymm7
    vmulpd    %ymm4, %ymm8, %ymm8

    vaddpd    0(%rdx,%rbx,8), %ymm5, %ymm5
    vaddpd   32(%rdx,%rbx,8), %ymm6, %ymm6
    vaddpd   64(%rdx,%rbx,8), %ymm7, %ymm7
    vaddpd   96(%rdx,%rbx,8), %ymm8, %ymm8

    vmovupd   %ymm5,  0(%rdx,%rbx,8)
    vmovupd   %ymm6, 32(%rdx,%rbx,8)
    vmovupd   %ymm7, 64(%rdx,%rbx,8)
    vmovupd   %ymm8, 96(%rdx,%rbx,8)

    add     $16, %rbx
    cmp     %r13, %rbx
    jb      .Lmain16

.Lmain8_check:
    mov     %rdi, %r13
    and     $-8, %r13
    cmp     %r13, %rbx
    jae     .Lmain4_check

.Lmain8:
    vmovupd   0(%r12,%rbx,8), %ymm5
    vmovupd  32(%r12,%rbx,8), %ymm6

    vmulpd    0(%rcx,%rbx,8), %ymm5, %ymm9
    vaddpd    %ymm9,  %ymm0, %ymm0
    vmulpd   32(%rcx,%rbx,8), %ymm6, %ymm10
    vaddpd    %ymm10, %ymm1, %ymm1

    vmulpd    %ymm4, %ymm5, %ymm5
    vmulpd    %ymm4, %ymm6, %ymm6
    vaddpd    0(%rdx,%rbx,8), %ymm5, %ymm5
    vaddpd   32(%rdx,%rbx,8), %ymm6, %ymm6
    vmovupd   %ymm5,  0(%rdx,%rbx,8)
    vmovupd   %ymm6, 32(%rdx,%rbx,8)

    add     $8, %rbx
    cmp     %r13, %rbx
    jb      .Lmain8

.Lmain4_check:
    mov     %rdi, %r13
    and     $-4, %r13
    cmp     %r13, %rbx
    jae     .Lreduce

.Lmain4:
    vmovupd   0(%r12,%rbx,8), %ymm5

    vmulpd    0(%rcx,%rbx,8), %ymm5, %ymm9
    vaddpd    %ymm9, %ymm0, %ymm0

    vmulpd    %ymm4, %ymm5, %ymm5
    vaddpd    0(%rdx,%rbx,8), %ymm5, %ymm5
    vmovupd   %ymm5, 0(%rdx,%rbx,8)

    add     $4, %rbx
    cmp     %r13, %rbx
    jb      .Lmain4

.Lreduce:
    # horizontal reduction of ymm0..ymm3 into xmm0 (scalar)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0[0] = vector part of acc

    # scalar tail for remaining j
    cmp     %rdi, %rbx
    jae     .Lstore

.Ltail:
    vmovsd  (%r12,%rbx,8), %xmm5         # A[i][j]
    vmulsd  (%rcx,%rbx,8), %xmm5, %xmm6  # * y_1[j]
    vaddsd  %xmm6, %xmm0, %xmm0

    vmulsd  %xmm4, %xmm5, %xmm5          # A[i][j] * y_2[i]
    vaddsd  (%rdx,%rbx,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rbx,8)

    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Ltail

.Lstore:
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)

    add     %r10, %r12                   # advance to next row of A
    inc     %r11
    cmp     %rdi, %r11
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
