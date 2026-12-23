.globl gemm
.text

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    # Save arguments
    mov %rdi, %r12       # ni
    mov %rsi, %r13       # nj
    mov %rdx, %r14       # nk
    mov %r8, %rbx        # A
    mov %r9, %rbp        # B
    mov %rcx, %r15       # C

    # Broadcast alpha and beta to [x, x] for vector use
    vmovapd %xmm0, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm2   # xmm2 = [alpha, alpha]
    vmovapd %xmm1, %xmm3
    vunpcklpd %xmm3, %xmm3, %xmm3   # xmm3 = [beta, beta]

    xor %eax, %eax       # i = 0

.Li:
    xor %ecx, %ecx       # j = 0

.Lj:
    mov %r13, %r11
    sub %rcx, %r11
    cmp $4, %r11
    jb .Lrem

    # Vector of 4 columns
    vpxor %xmm0, %xmm0, %xmm0      # acc = 0
    xor %edx, %edx                  # k = 0
    mov %rbx, %rdi                 # ptr to A[i][0]
    lea (%rbp, %rcx, 8), %rsi      # ptr to B[0][j]

.Lk_vec:
    vmovsd (%rdi), %xmm1            # xmm1 = [A[i][k], 0]
    vunpcklpd %xmm1, %xmm1, %xmm1  # xmm1 = [A[i][k], A[i][k]]
    vmulpd (%rsi), %xmm1, %xmm4     # xmm4 = B[k][j..j+3] * A[i][k]
    vaddpd %xmm4, %xmm0, %xmm0      # acc += xmm4

    add $8, %rdi                    # A[i][k+1]
    lea (%rsi, %r13, 8), %rsi      # B[k+1][j]

    inc %edx
    cmp %r14, %rdx
    jne .Lk_vec

    # C[i][j..j+3] = alpha * acc + beta * C[i][j..j+3]
    lea (%r15, %rcx, 8), %rdi
    vmovupd (%rdi), %xmm4           # load C[i][j..j+3]
    vmulpd %xmm3, %xmm4, %xmm4     # beta * C[i][j..j+3]
    vmulpd %xmm2, %xmm0, %xmm5     # alpha * acc
    vaddpd %xmm5, %xmm4, %xmm4     # beta*C + alpha*acc
    vmovupd %xmm4, (%rdi)           # store

    add $4, %rcx
    jmp .Lj

.Lrem:
    cmp %r13, %rcx
    jae .Lnext_i

.Lrem_col:
    vpxor %xmm0, %xmm0, %xmm0
    mov %rbx, %rdi
    lea (%rbp, %rcx, 8), %rsi
    xor %edx, %edx

.Lk_rem:
    movsd (%rdi), %xmm1
    vmulsd (%rsi), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    add $8, %rdi
    lea (%rsi, %r13, 8), %rsi

    inc %edx
    cmp %r14, %rdx
    jne .Lk_rem

    lea (%r15, %rcx, 8), %rdi
    movsd (%rdi), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1     # beta * C[i][j]
    vmulsd %xmm2, %xmm0, %xmm5     # alpha * acc
    vaddsd %xmm5, %xmm1, %xmm1
    movsd %xmm1, (%rdi)

    inc %rcx
    cmp %r13, %rcx
    jb .Lrem_col

.Lnext_i:
    lea (%rbx, %r14, 8), %rbx
    lea (%r15, %r13, 8), %r15

    inc %rax
    cmp %r12, %rax
    jb .Li

    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
