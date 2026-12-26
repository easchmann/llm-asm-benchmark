# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i
# GNU as, AT&T syntax, System V x86-64.

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push    %rbx

    # rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
    mov     %rsi, %rbx          # rbx = m
    and     $-4, %rbx           # rbx = m & -4  (vector k limit, multiples of 4)
    mov     %rdx, %r9           # r9 = current row of C (starts at C)
    mov     %rcx, %r8           # r8 = row i of A
    mov     %rcx, %r10          # r10 = row j of A (reset to A for each i)
    xor     %edx, %edx          # i = 0
    xor     %r11d, %r11d        # j = 0

.Li_loop:
    cmp     %rdi, %rdx
    jge     .Ldone
    mov     %rcx, %r10          # r10 = A (row j pointer resets each row i)
    xor     %r11d, %r11d        # j = 0
.Lj_loop:
    cmp     %rdx, %r11
    jg      .Lj_next            # only j <= i

    # ---- dot product d = sum_k A[i][k]*A[j][k] ----
    vxorps  %ymm2, %ymm2, %ymm2     # accumulator (4 double lanes)
    xor     %eax, %eax              # k = 0
.Lkvec:
    cmp     %rbx, %rax
    jae     .Lktail
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    jmp     .Lkvec
.Lktail:
    cmp     %rsi, %rax
    jae     .Lreduce
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Lktail

.Lreduce:
    # reduce 4-lane accumulator ymm2 to a scalar (doubles)
    vextractf128 $1, %ymm2, %xmm3    # xmm3 = [s2, s3]
    vaddpd  %xmm2, %xmm3, %xmm3      # xmm3 = [s0+s2, s1+s3]
    vhaddpd %xmm3, %xmm3, %xmm3      # xmm3[0] = (s0+s2)+(s1+s3) = d
    vmulsd  %xmm0, %xmm3, %xmm3      # d * alpha

    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm2    # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    lea     (%r10,%rsi,8), %r10     # next row j of A
    inc     %r11
    jmp     .Lj_loop

.Lj_next:
    lea     (%r9,%rdi,8), %r9       # next row of C
    lea     (%r8,%rsi,8), %r8       # next row i of A
    inc     %rdx
    jmp     .Li_loop

.Ldone:
    pop     %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
