    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # n <= 0 -> done
    test    %rdi, %rdi
    jle     .Ldone

    # broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14        # alpha vector
    vmovapd %xmm1, %xmm15             # beta scalar in xmm15

    mov     %rdi, %r8                 # n
    mov     %rsi, %r9                 # m
    mov     %rdx, %r10                # C base
    mov     %rcx, %r11                # A base

    xor     %r12, %r12                # i = 0

.Li_loop:
    # row pointers
    # Ai = A + i*m*8
    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %r13       # r13 = A + i*m

    # Ci = C + i*n*8
    mov     %r12, %rax
    imul    %r8, %rax
    lea     (%r10,%rax,8), %r14       # r14 = C + i*n

    xor     %rbx, %rbx                # j = 0

    # number of j iterations = i+1
    mov     %r12, %r15
    inc     %r15                      # jcount = i+1

.Lj_loop:
    # compute dot = sum_k A[i][k]*A[j][k]
    # Aj = A + j*m*8
    mov     %rbx, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %rcx       # rcx = A + j*m

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %rdx, %rdx                # k = 0

    mov     %r9, %rsi
    and     $-8, %rsi                 # m rounded down to multiple of 8
    jz      .Ldot_tail4_pre

.Ldot8:
    vmovupd (%r13,%rdx,8), %ymm2
    vmovupd 32(%r13,%rdx,8), %ymm3
    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd 32(%rcx,%rdx,8), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rdx
    cmp     %rsi, %rdx
    jb      .Ldot8

.Ldot_tail4_pre:
    vaddpd  %ymm1, %ymm0, %ymm0

    mov     %r9, %rsi
    and     $-4, %rsi
    cmp     %rsi, %rdx
    jae     .Ldot_tail1_pre

.Ldot4:
    vmovupd (%r13,%rdx,8), %ymm2
    vmovupd (%rcx,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rdx
    cmp     %rsi, %rdx
    jb      .Ldot4

.Ldot_tail1_pre:
    # horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    cmp     %r9, %rdx
    jae     .Ldot_done

.Ldot1:
    vmovsd  (%r13,%rdx,8), %xmm2
    vmovsd  (%rcx,%rdx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rdx
    cmp     %r9, %rdx
    jb      .Ldot1

.Ldot_done:
    # C[i][j] = alpha*dot + beta*C[i][j]
    vmulsd  %xmm14, %xmm0, %xmm0      # alpha * dot  (xmm14 low = alpha)
    vmovsd  (%r14,%rbx,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1      # beta * C
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rbx,8)

    inc     %rbx
    cmp     %r15, %rbx
    jb      .Lj_loop

    inc     %r12
    cmp     %r8, %r12
    jb      .Li_loop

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
