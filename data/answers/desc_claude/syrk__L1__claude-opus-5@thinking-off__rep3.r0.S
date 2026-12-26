    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # not strictly needed, keep scalars
    vmovsd  %xmm0, %xmm0, %xmm12        # xmm12 = alpha
    vmovsd  %xmm1, %xmm1, %xmm13        # xmm13 = beta

    mov     %rdi, %r8                   # r8 = n
    mov     %rsi, %r9                   # r9 = m
    mov     %rdx, %r10                  # r10 = C base
    mov     %rcx, %r11                  # r11 = A base

    lea     0(,%r9,8), %r15             # r15 = m*8 = row stride of A in bytes

    xor     %r12, %r12                  # i = 0
    mov     %r10, %rbx                  # rbx = &C[i][0]
    mov     %r11, %r13                  # r13 = &A[i][0]

.Lrow_loop:
    xor     %r14, %r14                  # j = 0
    mov     %r11, %rax                  # rax = &A[j][0]

.Lcol_loop:
    # ---- dot product of A[i][*] and A[j][*], length m ----
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %r13, %rdi                  # p = &A[i][0]
    mov     %rax, %rsi                  # q = &A[j][0]
    mov     %r9, %rdx                   # k count remaining

    cmp     $16, %rdx
    jl      .Ldot_tail8

.Ldot_16:
    vmovupd 0(%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmovupd 64(%rdi), %ymm6
    vmovupd 96(%rdi), %ymm7
    vmovupd 0(%rsi), %ymm8
    vmovupd 32(%rsi), %ymm9
    vmovupd 64(%rsi), %ymm10
    vmovupd 96(%rsi), %ymm11
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $128, %rdi
    add     $128, %rsi
    sub     $16, %rdx
    cmp     $16, %rdx
    jge     .Ldot_16

.Ldot_tail8:
    cmp     $8, %rdx
    jl      .Ldot_tail4
    vmovupd 0(%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmovupd 0(%rsi), %ymm8
    vmovupd 32(%rsi), %ymm9
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $64, %rdi
    add     $64, %rsi
    sub     $8, %rdx

.Ldot_tail4:
    cmp     $4, %rdx
    jl      .Ldot_reduce
    vmovupd 0(%rdi), %ymm4
    vmovupd 0(%rsi), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx

.Ldot_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0 = partial dot (scalar)

    # scalar leftover (0..3 elements)
    test    %rdx, %rdx
    jle     .Ldot_done
.Ldot_scalar:
    vmovsd  0(%rdi), %xmm4
    vmulsd  0(%rsi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jg      .Ldot_scalar

.Ldot_done:
    # C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm12, %xmm0, %xmm0        # alpha*dot
    vmovsd  (%rbx,%r14,8), %xmm5        # C[i][j]
    vmulsd  %xmm13, %xmm5, %xmm5        # beta*C[i][j]
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r14,8)

    add     %r15, %rax                  # next row of A for j+1
    inc     %r14
    cmp     %r12, %r14
    jle     .Lcol_loop

    # advance to next row i
    lea     0(,%r8,8), %rdx             # n*8
    add     %rdx, %rbx                  # &C[i+1][0]
    add     %r15, %r13                  # &A[i+1][0]
    inc     %r12
    cmp     %r8, %r12
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
