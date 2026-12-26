    .text
    .globl mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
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

    # ---------------------------------------------------------------
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ---------------------------------------------------------------
    xor     %r10, %r10              # i = 0
    mov     %r9,  %r11              # rowptr = A  (A + i*n)
    lea     (,%rdi,8), %r15         # rowbytes = n*8

.L1_i:
    # ymm0..ymm3 = partial accumulators
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xor     %rbx, %rbx              # j = 0
    mov     %rdi, %r12
    and     $-16, %r12              # n - n%16
    je      .L1_tail8_chk

.L1_j16:
    vmovupd (%r11,%rbx,8),    %ymm4
    vmovupd 32(%r11,%rbx,8),  %ymm5
    vmovupd 64(%r11,%rbx,8),  %ymm6
    vmovupd 96(%r11,%rbx,8),  %ymm7
    vmovupd (%rcx,%rbx,8),    %ymm8
    vmovupd 32(%rcx,%rbx,8),  %ymm9
    vmovupd 64(%rcx,%rbx,8),  %ymm10
    vmovupd 96(%rcx,%rbx,8),  %ymm11
    vmulpd  %ymm8,  %ymm4, %ymm4
    vmulpd  %ymm9,  %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $16, %rbx
    cmp     %r12, %rbx
    jb      .L1_j16

.L1_tail8_chk:
    mov     %rdi, %r12
    and     $-8, %r12
    cmp     %r12, %rbx
    jae     .L1_tail4_chk

    vmovupd (%r11,%rbx,8),    %ymm4
    vmovupd 32(%r11,%rbx,8),  %ymm5
    vmovupd (%rcx,%rbx,8),    %ymm8
    vmovupd 32(%rcx,%rbx,8),  %ymm9
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $8, %rbx

.L1_tail4_chk:
    mov     %rdi, %r12
    and     $-4, %r12
    cmp     %r12, %rbx
    jae     .L1_reduce

    vmovupd (%r11,%rbx,8), %ymm4
    vmovupd (%rcx,%rbx,8), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $4, %rbx

.L1_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar remainder
    cmp     %rdi, %rbx
    jae     .L1_store
.L1_j1:
    vmovsd  (%r11,%rbx,8), %xmm4
    vmovsd  (%rcx,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    add     $1, %rbx
    cmp     %rdi, %rbx
    jb      .L1_j1

.L1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    add     %r15, %r11              # rowptr += n*8
    add     $1, %r10
    cmp     %rdi, %r10
    jb      .L1_i

    # ---------------------------------------------------------------
    # Loop 2: for j: x2[i] += A[j*n+i] * y_2[j]   (AXPY over i)
    # ---------------------------------------------------------------
    xor     %r10, %r10              # j = 0
    mov     %r9,  %r11              # rowptr = A + j*n

.L2_j:
    vbroadcastsd (%r8,%r10,8), %ymm15   # y_2[j]

    xor     %rbx, %rbx              # i = 0
    mov     %rdi, %r12
    and     $-16, %r12
    je      .L2_t8

.L2_i16:
    vmovupd (%rdx,%rbx,8),    %ymm0
    vmovupd 32(%rdx,%rbx,8),  %ymm1
    vmovupd 64(%rdx,%rbx,8),  %ymm2
    vmovupd 96(%rdx,%rbx,8),  %ymm3
    vmovupd (%r11,%rbx,8),    %ymm4
    vmovupd 32(%r11,%rbx,8),  %ymm5
    vmovupd 64(%r11,%rbx,8),  %ymm6
    vmovupd 96(%r11,%rbx,8),  %ymm7
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm0, (%rdx,%rbx,8)
    vmovupd %ymm1, 32(%rdx,%rbx,8)
    vmovupd %ymm2, 64(%rdx,%rbx,8)
    vmovupd %ymm3, 96(%rdx,%rbx,8)
    add     $16, %rbx
    cmp     %r12, %rbx
    jb      .L2_i16

.L2_t8:
    mov     %rdi, %r12
    and     $-8, %r12
    cmp     %r12, %rbx
    jae     .L2_t4

    vmovupd (%rdx,%rbx,8),    %ymm0
    vmovupd 32(%rdx,%rbx,8),  %ymm1
    vmovupd (%r11,%rbx,8),    %ymm4
    vmovupd 32(%r11,%rbx,8),  %ymm5
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm0, (%rdx,%rbx,8)
    vmovupd %ymm1, 32(%rdx,%rbx,8)
    add     $8, %rbx

.L2_t4:
    mov     %rdi, %r12
    and     $-4, %r12
    cmp     %r12, %rbx
    jae     .L2_t1

    vmovupd (%rdx,%rbx,8), %ymm0
    vmovupd (%r11,%rbx,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rbx,8)
    add     $4, %rbx

.L2_t1:
    cmp     %rdi, %rbx
    jae     .L2_next
.L2_i1:
    vmovsd  (%r11,%rbx,8), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  (%rdx,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rbx,8)
    add     $1, %rbx
    cmp     %rdi, %rbx
    jb      .L2_i1

.L2_next:
    add     %r15, %r11
    add     $1, %r10
    cmp     %rdi, %r10
    jb      .L2_j

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
