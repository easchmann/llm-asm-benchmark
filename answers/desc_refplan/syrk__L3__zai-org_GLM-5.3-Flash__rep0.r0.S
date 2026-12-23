# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i (lower triangle)
# GNU assembler, AT&T syntax, System V ABI, AVX (no AVX-512).

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push %rbx
    mov  %rsi, %rbx
    and  $-4, %rbx            # rbx = (m/4)*4, count of vector-processed k

    mov  %rdx, %r9            # r9 = current row of C
    xor  %edx, %edx           # rdx = i = 0
    mov  %rcx, %r8            # r8 = row i of A (advanced by 8*m each row)
.Lrow:
    cmp  %rdi, %rdx
    jge  .Ldone
    mov  %rcx, %r10           # r10 = row j of A (starts at A each row)
    xor  %r11d, %r11d         # r11 = j = 0
.Lcol:
    cmp  %rdx, %r11
    jg   .Lnextrow            # only j <= i

    # dot product d = sum_k A[i][k]*A[j][k]
    vxorpd %ymm2, %ymm2, %ymm2
    xor  %eax, %eax           # rax = k
.Lvec:
    cmp  %rbx, %rax
    jae  .Lvecdone
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add  $4, %rax
    jmp  .Lvec
.Lvecdone:
    # reduce the four lanes to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2      # {a0+a1, a2+a3}
    vhaddpd %xmm2, %xmm2, %xmm2     # {sum, sum}

    # scalar tail: k from rbx to m-1
    mov  %rbx, %rax
.Lscal:
    cmp  %rsi, %rax
    jae  .Lscaldone
    vmovsd (%r8,%rax,8), %xmm3
    vmulsd (%r10,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc  %rax
    jmp  .Lscal
.Lscaldone:

    # C[i][j] = beta*C[i][j] + alpha*d
    vmulsd %xmm2, %xmm0, %xmm3      # alpha * d
    vmovsd (%r9,%r11,8), %xmm4
    vmulsd %xmm4, %xmm1, %xmm4      # beta * C[i][j]
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r11,8)

    add  %rsi, %r10                 # advance row-j pointer by 8*m
    add  %rsi, %r10
    add  %rsi, %r10
    add  %rsi, %r10
    inc  %r11
    jmp  .Lcol

.Lnextrow:
    add  %rdi, %r9                  # C row += 8*n
    add  %rdi, %r9
    add  %rsi, %r8                  # A row i += 8*m
    add  %rsi, %r8
    inc  %rdx
    jmp  .Lrow

.Ldone:
    pop  %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
