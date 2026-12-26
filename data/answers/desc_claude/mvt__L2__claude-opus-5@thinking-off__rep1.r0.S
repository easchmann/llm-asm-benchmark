    .text
    .globl  mvt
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
    mov     %r9,  %r11          # A row pointer (A + i*n)
    xor     %rbx, %rbx          # i = 0

    mov     %r10, %r12
    shl     $3, %r12            # rowbytes = n*8

    # vector trip count: nv = n & ~3  (4 doubles per iteration)
    mov     %r10, %r13
    and     $-4, %r13           # nv

.Lrow:
    # ---- broadcast y_2[i] ----
    vbroadcastsd (%r8,%rbx,8), %ymm3        # ymm3 = y_2[i] x4

    vxorpd  %ymm0, %ymm0, %ymm0             # acc0
    vxorpd  %ymm1, %ymm1, %ymm1             # acc1

    xor     %rax, %rax                      # j = 0

    # ---- main unrolled-by-8 loop ----
    mov     %r10, %r14
    and     $-8, %r14                       # n & ~7
    test    %r14, %r14
    je      .Lv4

.Lloop8:
    vmovupd (%r11,%rax,8),   %ymm4          # A[i][j..j+3]
    vmovupd 32(%r11,%rax,8), %ymm5          # A[i][j+4..j+7]

    vmulpd  (%rcx,%rax,8),   %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%rax,8),   %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)

    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, 32(%rdx,%rax,8)

    add     $8, %rax
    cmp     %r14, %rax
    jb      .Lloop8

.Lv4:
    # ---- remaining groups of 4 ----
    cmp     %r13, %rax
    jae     .Lscalar_pre

.Lloop4:
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)

    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lloop4

.Lscalar_pre:
    # ---- horizontal reduce ymm0+ymm1 into xmm0 (scalar) ----
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0             # xmm0 = row dot (vector part)

    # ---- scalar tail ----
    cmp     %r10, %rax
    jae     .Lrow_store

.Lloop1:
    vmovsd  (%r11,%rax,8), %xmm4            # a = A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm4, %xmm4             # a * y_2[i]   (xmm3 low lane)
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)

    inc     %rax
    cmp     %r10, %rax
    jb      .Lloop1

.Lrow_store:
    vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rbx,8)

    add     %r12, %r11                      # A += n (bytes)
    inc     %rbx
    cmp     %r10, %rbx
    jb      .Lrow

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
