.text
.globl syrk
.type syrk, @function
.size syrk, .-syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# C is n x n row-major, A is n x m row-major
# Updates lower triangle: C[i][j] = beta*C[i][j] + alpha * dot(A[i], A[j]) for j <= i

syrk:
    mov     %rdi, %r8        # n
    mov     %rsi, %r9        # m
    mov     %rdx, %r10       # C
    mov     %rcx, %r11       # A
    movapd  %xmm0, %xmm6     # alpha
    movapd  %xmm1, %xmm7     # beta

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r13 = m * 8 (row stride of A in bytes)
    mov     %r9, %r13
    shl     $3, %r13

    xor     %r12, %r12       # i = 0

.Louter:
    cmp     %r12, %r8
    jge     .Ldone

    # r14 = &A[i][0] = A + i * m * 8
    mov     %r12, %r14
    imul    %r13, %r14
    lea     (%r11,%r14), %r14

    # r15 = &C[i][0] = C + i * n * 8
    mov     %r12, %r15
    imul    %r8, %r15
    lea     (%r10,%r15,8), %r15

    # rax = &A[0][0] (will point to A[j] row)
    mov     %r11, %rax

    xor     %rbx, %rbx       # j = 0

.Linner:
    # ---- Dot product: dot(A[i], A[j], m) ----
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %xmm4, %xmm4, %xmm4

    mov     %r14, %rdi
    mov     %rax, %rsi
    mov     %r9, %rcx
    shr     $3, %rcx

.Ldp_main:
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rdi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    add     $64, %rdi
    add     $64, %rsi
    dec     %rcx
    jnz     .Ldp_main

    # Tail: process remaining (m & 7) elements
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
    # Horizontal sum of ymm0 (4 doubles)
    vmovapd       %xmm0, %xmm2
    vextractf128  $1, %ymm0, %xmm3
    vaddpd        %xmm3, %xmm2, %xmm2
    # xmm2 = {a0+a2, a1+a3}
    vunpckhpd     %xmm2, %xmm2, %xmm3
    # xmm3 = {a1+a3, a1+a3}
    vaddpd        %xmm2, %xmm3, %xmm3
    # xmm3[0] = (a0+a2) + (a1+a3)

    # Horizontal sum of ymm1 (4 doubles)
    vmovapd       %xmm1, %xmm5
    vextractf128  $1, %ymm1, %xmm2
    vaddpd        %xmm2, %xmm5, %xmm5
    # xmm5 = {b0+b2, b1+b3}
    vunpckhpd     %xmm5, %xmm5, %xmm2
    vaddpd        %xmm5, %xmm2, %xmm2
    # xmm2[0] = (b0+b2) + (b1+b3)

    # dot = sum(ymm0) + sum(ymm1) + tail
    vaddpd    %xmm2, %xmm3, %xmm3
    vaddpd    %xmm4, %xmm3, %xmm3

    # ---- C[i][j] = beta * C[i][j] + alpha * dot ----
    movsd   (%r15), %xmm2
    mulsd   %xmm7, %xmm2          # beta * C[i][j]
    mulsd   %xmm6, %xmm3          # alpha * dot
    addsd   %xmm3, %xmm2          # beta*C + alpha*dot
    movsd   %xmm2, (%r15)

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
    pop     %rbx
    pop     %rbp
    ret
