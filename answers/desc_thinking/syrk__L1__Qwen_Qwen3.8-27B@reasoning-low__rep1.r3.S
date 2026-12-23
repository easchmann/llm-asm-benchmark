.text
.globl syrk
.type syrk, @function
.size syrk, .-syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# C is n x n row-major, A is n x m row-major
# C[i][j] = beta*C[i][j] + alpha * dot(A[i], A[j]) for j <= i

syrk:
    mov     %rdi, %r8        # n
    mov     %rsi, %r9        # m
    mov     %rdx, %r10       # C ptr
    mov     %rcx, %r11       # A ptr
    movsd   %xmm0, %xmm6     # alpha
    movsd   %xmm1, %xmm7     # beta

    push    %rbx
    push    %r12
    push    %r14
    push    %r15

    xor     %r12, %r12       # i = 0

.Louter:
    cmp     %r12, %r8
    jge     .Ldone

    # r14 = &A[i][0] = A + i * m * 8
    mov     %r12, %r14
    imul    %r9, %r14
    lea     (%r11, %r14, 8), %r14

    # r15 = &C[i][0] = C + i * n * 8
    mov     %r12, %r15
    imul    %r8, %r15
    lea     (%r10, %r15, 8), %r15

    # rax = &A[0][0], will advance to A[j]
    mov     %r11, %rax

    xor     %rbx, %rbx       # j = 0

.Linner:
    # dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %xmm5, %xmm5, %xmm5   # dot accumulator = 0

    mov     %r14, %rdi       # &A[i][0]
    mov     %rax, %rsi       # &A[j][0]
    mov     %r9, %rcx        # m

.Ldot:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%rsi), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Ldot

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r15), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3    # xmm3 = beta * C[i][j]
    vmulsd  %xmm6, %xmm5, %xmm4    # xmm4 = alpha * dot
    vaddsd  %xmm4, %xmm3, %xmm3    # xmm3 = result
    vmovsd  %xmm3, (%r15)          # store back

    # Advance to next j
    add     $8, %r15                # C[i][j+1]
    lea     (%rax, %r9, 8), %rax    # A[j+1] = A[j] + m*8
    inc     %rbx
    cmp     %r12, %rbx
    jle     .Linner

    # Next i
    inc     %r12
    jmp     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret
