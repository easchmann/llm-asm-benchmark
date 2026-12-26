    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#  n     -> %rdi
#  alpha -> %xmm0
#  beta  -> %xmm1
#  A     -> %rsi
#  B     -> %rdx
#  tmp   -> %rcx
#  x     -> %r8
#  y     -> %r9

gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    # broadcast alpha / beta
    vbroadcastsd %xmm0, %ymm14          # not strictly needed, keep scalars too
    vmovsd  %xmm0, %xmm0, %xmm12        # alpha (scalar)
    vmovsd  %xmm1, %xmm1, %xmm13        # beta  (scalar)

    mov     %rdi, %r10                  # n
    mov     %rdi, %r11
    shl     $3, %r11                    # row stride in bytes = n*8

    mov     %rsi, %r12                  # A row pointer
    mov     %rdx, %r13                  # B row pointer
    xor     %r14, %r14                  # i = 0

    # number of vector iterations: nv = n & ~3   (count of elements)
    mov     %r10, %r15
    and     $-4, %r15                   # r15 = n rounded down to multiple of 4

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0         # accA vec
    vxorpd  %ymm1, %ymm1, %ymm1         # accB vec
    vxorpd  %ymm2, %ymm2, %ymm2         # accA vec 2
    vxorpd  %ymm3, %ymm3, %ymm3         # accB vec 2

    xor     %rbx, %rbx                  # j = 0

    # ---- 8-wide unrolled main loop ----
    mov     %r10, %rax
    and     $-8, %rax                   # n8 = n & ~7
    test    %rax, %rax
    jz      .Lvec4_check

.Lvec8_loop:
    vmovupd (%r8,%rbx,8), %ymm4
    vmovupd 32(%r8,%rbx,8), %ymm5

    vmovupd (%r12,%rbx,8), %ymm6
    vmovupd 32(%r12,%rbx,8), %ymm7
    vmovupd (%r13,%rbx,8), %ymm8
    vmovupd 32(%r13,%rbx,8), %ymm9

    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm1
    vfmadd231pd %ymm5, %ymm9, %ymm3

    add     $8, %rbx
    cmp     %rax, %rbx
    jb      .Lvec8_loop

.Lvec4_check:
    # ---- remaining 4-wide iteration (at most one) ----
    cmp     %r15, %rbx
    jae     .Lvec_reduce

.Lvec4_loop:
    vmovupd (%r8,%rbx,8), %ymm4
    vmovupd (%r12,%rbx,8), %ymm6
    vmovupd (%r13,%rbx,8), %ymm8
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm4, %ymm8, %ymm1
    add     $4, %rbx
    cmp     %r15, %rbx
    jb      .Lvec4_loop

.Lvec_reduce:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    # horizontal sum ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    # ---- scalar tail ----
    cmp     %r10, %rbx
    jae     .Lrow_store

.Ltail_loop:
    vmovsd  (%r8,%rbx,8), %xmm4
    vmovsd  (%r12,%rbx,8), %xmm6
    vmovsd  (%r13,%rbx,8), %xmm8
    vfmadd231sd %xmm4, %xmm6, %xmm0
    vfmadd231sd %xmm4, %xmm8, %xmm1
    inc     %rbx
    cmp     %r10, %rbx
    jb      .Ltail_loop

.Lrow_store:
    # tmp[i] = accA ; y[i] = alpha*accA + beta*accB
    vmovsd  %xmm0, (%rcx,%r14,8)
    vmulsd  %xmm13, %xmm1, %xmm1        # beta * accB
    vfmadd231sd %xmm12, %xmm0, %xmm1    # += alpha * accA
    vmovsd  %xmm1, (%r9,%r14,8)

    add     %r11, %r12
    add     %r11, %r13
    inc     %r14
    cmp     %r10, %r14
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
