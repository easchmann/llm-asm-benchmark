# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# Updates only the lower triangle (including diagonal) of C:
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i

.text
.globl syrk
.type syrk, @function
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # r12 = mBytes = m*8
    mov %rsi, %r12
    shl $3, %r12

    # r13 = nBytes = n*8
    mov %rdi, %r13
    shl $3, %r13

    # rbx = A_base
    mov %rcx, %rbx

    # rbp = A_end = A_base + n*mBytes
    mov %rdi, %rbp
    imul %r12, %rbp
    add %rbx, %rbp

    # r14 = rowA_i = A_base   (advances by mBytes each outer iteration)
    mov %rcx, %r14
    # r15 = Crow_i = C        (advances by nBytes each outer iteration)
    mov %rdx, %r15

.Louter:
    cmp %rbp, %r14
    jae .Ldone               # if rowA_i >= A_end -> done

    mov %rbx, %rax           # rowA_j = A_base
    mov %r15, %rcx           # Celem = Crow_i

.Linner:
    cmp %r14, %rax
    ja .Linner_done          # if rowA_j > rowA_i -> break

    mov %r14, %rdx           # pA = rowA_i
    mov %rax, %rsi           # pB = rowA_j
    lea (%r14,%r12,1), %rdi  # kEnd = rowA_i + mBytes

    vxorpd %ymm2, %ymm2, %ymm2

.Lk_vec:
    lea 32(%rdx), %r8
    cmp %rdi, %r8
    ja .Lk_scalar
    vmovupd (%rdx), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $32, %rdx
    add $32, %rsi
    jmp .Lk_vec

.Lk_scalar:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lk_rem:
    cmp %rdi, %rdx
    jae .Lk_done
    vmovsd (%rdx), %xmm3
    vmovsd (%rsi), %xmm4
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add $8, %rdx
    add $8, %rsi
    jmp .Lk_rem

.Lk_done:
    vmovsd (%rcx), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5   # beta * C_old
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * sum
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx)

    add %r12, %rax                # rowA_j += mBytes
    add $8, %rcx                  # Celem += 8
    jmp .Linner

.Linner_done:
    add %r12, %r14                # rowA_i += mBytes
    add %r13, %r15                # Crow_i += nBytes
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size syrk, .-syrk
