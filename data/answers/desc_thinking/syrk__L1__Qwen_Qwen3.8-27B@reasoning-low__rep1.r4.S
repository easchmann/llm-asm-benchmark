.text
.globl syrk
.type syrk, @function
.size syrk, .-syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, r8=A
# C is n x n row-major, A is n x m row-major
# C[i][j] = beta*C[i][j] + alpha * dot(A[i], A[j]) for j <= i

syrk:
    push    %rbx
    push    %r12
    push    %r14
    push    %r15
    push    %r8
    push    %r9

    mov     %rdi, %r12       # r12 = n
    mov     %rsi, %r15       # r15 = m
    mov     %rdx, %r14       # r14 = C base
    mov     %r8, %rbx        # rbx = A base
    movsd   %xmm0, %xmm6     # alpha
    movsd   %xmm1, %xmm7     # beta

    xor     %r8, %r8         # i = 0

.Louter:
    cmp     %r12, %r8
    jge     .Ldone

    # r10 = &A[i][0] = A + i * m * 8
    mov     %r8, %r10
    imul    %r15, %r10
    lea     (%rbx, %r10, 8), %r10

    # rcx = &C[i][0] = C + i * n * 8
    mov     %r8, %rcx
    imul    %r12, %rcx
    lea     (%r14, %rcx, 8), %rcx

    # rax = &A[0][0], will advance each inner iteration
    mov     %rbx, %rax

    xor     %r9, %r9         # j = 0

.Linner:
    # dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %xmm5, %xmm5, %xmm5

    mov     %r10, %rdi       # ptr to A[i][0]
    mov     %rax, %rsi       # ptr to A[j][0]
    mov     %r15, %rdx       # m (loop count)

.Ldot:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%rsi), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jnz     .Ldot

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3
    vmulsd  %xmm6, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)

    # Advance to next j
    add     $8, %rcx                     # C[i][j+1]
    lea     (%rax, %r15, 8), %rax        # A[j+1] = A[j] + m*8
    inc     %r9
    cmp     %r8, %r9
    jle     .Linner

    # Next i
    inc     %r8
    jmp     .Louter

.Ldone:
    pop     %r9
    pop     %r8
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret
