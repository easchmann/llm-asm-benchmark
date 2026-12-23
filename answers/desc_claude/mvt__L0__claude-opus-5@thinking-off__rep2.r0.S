    .text
    .globl mvt
    .type mvt, @function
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

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     %rdi, %r10          # n
    mov     %r9,  %r11          # A row pointer
    xor     %rbx, %rbx          # i = 0

    # vectorized main length: nv = n & ~3
    mov     %r10, %r12
    and     $-4, %r12           # nv (multiple of 4)

.Lrow:
    # ---- load scalar y_2[i] broadcast ----
    vbroadcastsd (%r8,%rbx,8), %ymm3        # y2i

    vxorpd  %xmm0, %xmm0, %xmm0             # acc (ymm0) = 0
    vxorpd  %xmm1, %xmm1, %xmm1             # acc2
    xor     %r13, %r13                      # j = 0

    test    %r12, %r12
    jle     .Ltail_setup

    # unroll by 8 if possible: nv8 = n & ~7
    mov     %r10, %r14
    and     $-8, %r14
    test    %r14, %r14
    jle     .Lv4

.Lv8:
    vmovupd (%r11,%r13,8), %ymm4            # A[i,j..j+3]
    vmovupd 32(%r11,%r13,8), %ymm5          # A[i,j+4..j+7]

    vmovupd (%rcx,%r13,8), %ymm6            # y_1[j..]
    vmovupd 32(%rcx,%r13,8), %ymm7

    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm1

    vmovupd (%rdx,%r13,8), %ymm6            # x2[j..]
    vmovupd 32(%rdx,%r13,8), %ymm7
    vfmadd231pd %ymm4, %ymm3, %ymm6
    vfmadd231pd %ymm5, %ymm3, %ymm7
    vmovupd %ymm6, (%rdx,%r13,8)
    vmovupd %ymm7, 32(%rdx,%r13,8)

    add     $8, %r13
    cmp     %r14, %r13
    jb      .Lv8

.Lv4:
    cmp     %r12, %r13
    jae     .Ltail_setup
.Lv4loop:
    vmovupd (%r11,%r13,8), %ymm4
    vmovupd (%rcx,%r13,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vmovupd (%rdx,%r13,8), %ymm7
    vfmadd231pd %ymm4, %ymm3, %ymm7
    vmovupd %ymm7, (%rdx,%r13,8)
    add     $4, %r13
    cmp     %r12, %r13
    jb      .Lv4loop

.Ltail_setup:
    # horizontal reduce ymm0 + ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0             # xmm0 = partial dot

    # scalar tail
    cmp     %r10, %r13
    jae     .Lrow_store
.Ltail:
    vmovsd  (%r11,%r13,8), %xmm4            # a = A[i,j]
    vmovsd  (%rcx,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    vmovsd  (%rdx,%r13,8), %xmm6
    vfmadd231sd %xmm4, %xmm3, %xmm6
    vmovsd  %xmm6, (%rdx,%r13,8)
    add     $1, %r13
    cmp     %r10, %r13
    jb      .Ltail

.Lrow_store:
    vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rbx,8)

    # advance row
    lea     (%r11,%r10,8), %r11
    add     $1, %rbx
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
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
