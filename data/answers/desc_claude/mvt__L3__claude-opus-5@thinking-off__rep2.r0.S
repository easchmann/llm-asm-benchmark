    .text
    .globl mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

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

    mov     %rdi, %r10          # n
    mov     %r9,  %r11          # A row pointer (advances by n*8 each row)
    xor     %r12, %r12          # i = 0

    mov     %r10, %r13
    shl     $3, %r13            # row stride in bytes = n*8

    # vectorized main-loop length: nv = n & ~3
    mov     %r10, %r14
    and     $-4, %r14           # nv (multiple of 4)

.Lrow_loop:
    # broadcast y_2[i]
    vbroadcastsd (%r8,%r12,8), %ymm3     # ymm3 = y2i (4 copies)

    vxorpd  %ymm0, %ymm0, %ymm0          # acc0
    vxorpd  %ymm1, %ymm1, %ymm1          # acc1

    xor     %rbx, %rbx                   # j = 0

    # ---- unrolled-by-8 vector loop ----
    mov     %r10, %r15
    and     $-8, %r15                    # n & ~7
    test    %r15, %r15
    je      .Lv4_pre

.Lv8_loop:
    vmovupd (%r11,%rbx,8),    %ymm4      # A[i][j..j+3]
    vmovupd 32(%r11,%rbx,8),  %ymm5      # A[i][j+4..j+7]

    vmulpd  (%rcx,%rbx,8),    %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  32(%rcx,%rbx,8),  %ymm5, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    vmulpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  (%rdx,%rbx,8),    %ymm4, %ymm4
    vaddpd  32(%rdx,%rbx,8),  %ymm5, %ymm5
    vmovupd %ymm4, (%rdx,%rbx,8)
    vmovupd %ymm5, 32(%rdx,%rbx,8)

    add     $8, %rbx
    cmp     %r15, %rbx
    jb      .Lv8_loop

.Lv4_pre:
    cmp     %r14, %rbx
    jae     .Lv_reduce

.Lv4_loop:
    vmovupd (%r11,%rbx,8),    %ymm4
    vmulpd  (%rcx,%rbx,8),    %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%rbx,8),    %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rbx,8)
    add     $4, %rbx
    cmp     %r14, %rbx
    jb      .Lv4_loop

.Lv_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0          # xmm0 = dot (scalar)

    # ---- scalar tail ----
    cmp     %r10, %rbx
    jae     .Lrow_store

.Ltail_loop:
    vmovsd  (%r11,%rbx,8), %xmm4         # a = A[i][j]
    vmovsd  (%rcx,%rbx,8), %xmm5         # y1[j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm4, %xmm4          # a * y2i  (low lane of ymm3)
    vaddsd  (%rdx,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rbx,8)

    inc     %rbx
    cmp     %r10, %rbx
    jb      .Ltail_loop

.Lrow_store:
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    add     %r13, %r11                   # A += n
    inc     %r12
    cmp     %r10, %r12
    jb      .Lrow_loop

    vzeroupper

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
