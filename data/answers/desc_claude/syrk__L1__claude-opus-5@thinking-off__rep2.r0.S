    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Broadcast alpha and beta to all lanes (we only use low lane, but keep simple)
    vmovsd  %xmm0, %xmm0, %xmm0          # alpha in xmm0 low
    vmovsd  %xmm1, %xmm1, %xmm1          # beta  in xmm1 low

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r8                    # r8  = n
    mov     %rsi, %r9                    # r9  = m
    mov     %rdx, %r10                   # r10 = C
    mov     %rcx, %r11                   # r11 = A

    # byte stride of a row of A = m*8
    mov     %r9, %r13
    shl     $3, %r13                     # r13 = m*8

    # byte stride of a row of C = n*8
    mov     %r8, %r14
    shl     $3, %r14                     # r14 = n*8

    xor     %r12, %r12                   # i = 0
    mov     %r10, %rbx                   # rbx = &C[i][0]
    mov     %r11, %r15                   # r15 = &A[i][0]

.Lrow_loop:
    # inner loop over j = 0 .. i
    xor     %rsi, %rsi                   # j = 0
    mov     %r11, %rdi                   # rdi = &A[j][0]

.Lcol_loop:
    # --- dot product of A[i][0..m-1] and A[j][0..m-1] ---
    mov     %r15, %rax                   # pA = &A[i][k]
    mov     %rdi, %rdx                   # pB = &A[j][k]
    mov     %r9, %rcx                    # kleft = m

    vxorpd  %xmm2, %xmm2, %xmm2          # acc0 (ymm2)
    vxorpd  %xmm3, %xmm3, %xmm3          # acc1 (ymm3)

    cmp     $8, %rcx
    jb      .Lk4

.Lk8_loop:
    vmovupd 0(%rax), %ymm4
    vmovupd 32(%rax), %ymm5
    vmovupd 0(%rdx), %ymm6
    vmovupd 32(%rdx), %ymm7
    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $64, %rax
    add     $64, %rdx
    sub     $8, %rcx
    cmp     $8, %rcx
    jae     .Lk8_loop

.Lk4:
    vaddpd  %ymm3, %ymm2, %ymm2          # fold acc1 into acc0

    cmp     $4, %rcx
    jb      .Lk1_prep

.Lk4_loop:
    vmovupd 0(%rax), %ymm4
    vmovupd 0(%rdx), %ymm6
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rcx
    cmp     $4, %rcx
    jae     .Lk4_loop

.Lk1_prep:
    # horizontal sum of ymm2 into xmm2 (low scalar)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2          # [a0+a2, a1+a3]
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2          # scalar sum

    test    %rcx, %rcx
    je      .Lk_done

.Lk1_loop:
    vmovsd  0(%rax), %xmm4
    vmovsd  0(%rdx), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jne     .Lk1_loop

.Lk_done:
    # C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm0, %xmm2, %xmm2          # alpha * dot
    lea     (%rbx,%rsi,8), %rax          # &C[i][j]
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5          # beta * C[i][j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    add     %r13, %rdi                   # next row of A (j+1)
    inc     %rsi
    cmp     %r12, %rsi
    jbe     .Lcol_loop                   # while j <= i

    # next i
    add     %r14, %rbx                   # &C[i+1][0]
    add     %r13, %r15                   # &A[i+1][0]
    inc     %r12
    cmp     %r8, %r12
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

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
