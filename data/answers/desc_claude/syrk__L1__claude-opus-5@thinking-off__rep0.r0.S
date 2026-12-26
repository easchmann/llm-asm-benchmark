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

    # broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm14      # alpha (vector)
    vmovapd %xmm0, %xmm12           # alpha (scalar in xmm12)
    vmovapd %xmm1, %xmm13           # beta  (scalar in xmm13)

    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # m
    mov     %rdx, %r10              # C
    mov     %rcx, %r11              # A

    # byte strides
    mov     %r8, %r12
    shl     $3, %r12                # n*8  = C row stride
    mov     %r9, %r13
    shl     $3, %r13                # m*8  = A row stride

    xor     %rbx, %rbx              # i = 0
    mov     %r10, %r14              # Crow = C + i*n*8
    mov     %r11, %r15              # Arow_i = A + i*m*8

.Li_loop:
    # inner loop over j = 0 .. i
    xor     %rax, %rax              # j = 0
    mov     %r11, %rcx              # Arow_j = A

.Lj_loop:
    # dot = sum_k Arow_i[k] * Arow_j[k]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %r9, %rsi               # k count remaining
    mov     %r15, %rdi              # ptr into Arow_i
    mov     %rcx, %rdx              # ptr into Arow_j

    cmp     $16, %rsi
    jl      .Lk_tail4

.Lk_16:
    vmovupd 0(%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmovupd 64(%rdi), %ymm6
    vmovupd 96(%rdi), %ymm7
    vmulpd  0(%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vmulpd  64(%rdx), %ymm6, %ymm6
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $128, %rdi
    add     $128, %rdx
    sub     $16, %rsi
    cmp     $16, %rsi
    jge     .Lk_16

.Lk_tail4:
    cmp     $4, %rsi
    jl      .Lk_reduce
.Lk_4:
    vmovupd 0(%rdi), %ymm4
    vmulpd  0(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rdi
    add     $32, %rdx
    sub     $4, %rsi
    cmp     $4, %rsi
    jge     .Lk_4

.Lk_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = partial dot (scalar)

    # scalar leftovers
    test    %rsi, %rsi
    jle     .Lk_done
.Lk_1:
    vmovsd  0(%rdi), %xmm4
    vmulsd  0(%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    add     $8, %rdi
    add     $8, %rdx
    dec     %rsi
    jg      .Lk_1

.Lk_done:
    # C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm12, %xmm0, %xmm0            # alpha*dot
    vmovsd  (%r14,%rax,8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1            # beta*C
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)

    add     %r13, %rcx              # Arow_j += m*8
    inc     %rax
    cmp     %rbx, %rax
    jle     .Lj_loop

    # next i
    add     %r12, %r14              # Crow += n*8
    add     %r13, %r15              # Arow_i += m*8
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
