.text
.globl syrk
.type syrk, @function
.size syrk, .-syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# C is n x n row-major, A is n x m row-major
# Updates lower triangle: C[i][j] = beta*C[i][j] + alpha * dot(A[i], A[j]) for j <= i

syrk:
    mov     %rdi, %r8
    mov     %rsi, %r9
    mov     %rdx, %r10
    mov     %rcx, %r11
    movapd  %xmm0, %xmm6          # alpha
    movapd  %xmm1, %xmm7          # beta

    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r13 = m * 8 (row stride of A in bytes)
    mov     %r9, %r13
    shl     $3, %r13

    xor     %r12, %r12            # i = 0

.Louter:
    cmp     %r12, %r8
    jge     .Ldone

    # r14 = &A[i][0] = A + i*m*8
    mov     %r12, %r14
    imul    %r13, %r14
    lea     (%r11,%r14), %r14

    # r15 = &C[i][0] = C + i*n*8
    mov     %r12, %r15
    imul    %r8, %r15
    lea     (%r10,%r15,8), %r15

    # rax = &A[0][0] (A[j] pointer, starts at j=0)
    mov     %r11, %rax

    xor     %rbx, %rbx            # j = 0

.Linner:
    # ---- Dot product: dot(A[i], A[j], m) ----
    vpxor   %ymm0, %ymm0, %ymm0   # acc0 = 0
    vpxor   %ymm1, %ymm1, %ymm1   # acc1 = 0
    vpxor   %xmm4, %xmm4, %xmm4   # tail_acc = 0

    mov     %r14, %rdi            # ptr to A[i]
    mov     %rax, %rsi            # ptr to A[j]
    mov     %r9, %rcx
    shr     $3, %rcx              # m/8 iterations

.Ldp_main:
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vfmulpd %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0

    vmovupd 32(%rdi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vfmulpd %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1

    add     $64, %rdi
    add     $64, %rsi
    dec     %rcx
    jnz     .Ldp_main

    # Tail: process remaining (m & 7) elements scalar
    mov     %r9, %rcx
    and     $7, %rcx
    jz      .Ldp_sum

.Ldp_tail:
    movsd   (%rdi), %xmm5
    mulsd   (%rsi), %xmm5
    addsd   %xmm5, %xmm4
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Ldp_tail

.Ldp_sum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm2
    vmovapd       %xmm0, %xmm2
    vextractf128  $1, %ymm0, %xmm3
    vaddpd        %xmm3, %xmm2
    vshufpd       $1, %xmm2, %xmm3
    vaddpd        %xmm3, %xmm2

    # Horizontal sum of ymm1 (4 doubles) -> xmm3
    vmovapd       %xmm1, %xmm3
    vextractf128  $1, %ymm1, %xmm5
    vaddpd        %xmm5, %xmm3
    vshufpd       $1, %xmm3, %xmm5
    vaddpd        %xmm5, %xmm3

    # dot = sum(ymm0) + sum(ymm1) + tail
    vaddpd        %xmm3, %xmm2
    vaddpd        %xmm4, %xmm2

    # ---- C[i][j] = beta * C[i][j] + alpha * dot ----
    movsd   (%r15), %xmm3
    mulsd   %xmm7, %xmm3          # beta * C[i][j]
    mulsd   %xmm6, %xmm2          # alpha * dot
    addsd   %xmm2, %xmm3          # beta*C + alpha*dot
    movsd   %xmm3, (%r15)

    # Advance to next j
    add     $8, %r15              # C[i][j+1]
    add     %r13, %rax            # A[j+1]
    inc     %rbx
    cmp     %r12, %rbx
    jle     .Linner

    # Next i
    inc     %r12
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
