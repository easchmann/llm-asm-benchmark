# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C: n x n row-major, A: n x m row-major.
# For j <= i:  C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# Entries above the diagonal are left untouched.

    .text
    .globl syrk
    .type  syrk, @function
    .p2align 4
syrk:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    sub  $16, %rsp                 # local storage for alpha / beta
    vmovsd %xmm0, (%rsp)           # [rsp]   = alpha
    vmovsd %xmm1, 8(%rsp)          # [rsp+8] = beta

    mov  %rdi, %rdi                # rdi = n   (preserved through loops)
    mov  %rsi, %rsi                # rsi = m   (preserved through loops)
    mov  %rcx, %r12                # r12 = A + i*m  (current row i of A) -> starts at A
    xor  %rbx, %rbx                # rbx = i = 0

.Li_loop:
    # r13 = C + i*n  (row i of C)
    mov  %rbx, %r13
    imul %rdi, %r13
    lea  (%rdx,%r13,8), %r13       # rdx = C (untouched)

    xor  %rbp, %rbp                # j = 0

.Lj_loop:
    # r9 = A + j*m  (row j of A)
    mov  %rbp, %r9
    imul %rsi, %r9
    lea  (%r12,%r9,8), %r9
    mov  %rsi, %r10                # r10 = k counter = m
    mov  %r12, %r8                 # r8 = A + i*m (row i of A)

    vxorpd %xmm0, %xmm0, %xmm0     # acc0 = 0 (zeroes full ymm0)
    vxorpd %xmm1, %xmm1, %xmm1     # acc1 = 0
    vxorpd %xmm3, %xmm3, %xmm3     # scalar tail accumulator = 0

    # Process 8 doubles per iteration (two ymm blocks)
.Lk8:
    cmp  $8, %r10
    jl   .Lk4
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0     # acc0 += Ai*Aj
    vmovupd 32(%r8), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1     # acc1 += Ai*Aj
    add  $64, %r8
    add  $64, %r9
    sub  $8, %r10
    jmp  .Lk8

    # Process 4 doubles
.Lk4:
    cmp  $4, %r10
    jl   .Lk1
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add  $32, %r8
    add  $32, %r9
    sub  $4, %r10

    # Scalar tail
.Lk1:
    test %r10, %r10
    jz   .Lred
    vmovsd (%r8), %xmm4
    vmovsd (%r9), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    add  $8, %r8
    add  $8, %r9
    dec  %r10
    jmp  .Lk1

    # Horizontal reduction of ymm accumulators -> xmm2 = dot product
.Lred:
    vaddpd %ymm1, %ymm0, %ymm0     # ymm0 = acc0 + acc1
    vextractf128 $1, %ymm0, %xmm2  # xmm2 = lanes 2,3
    vaddpd %xmm0, %xmm2, %xmm2     # xmm2 = [l0+l2, l1+l3]
    vhaddpd %xmm2, %xmm2, %xmm2    # xmm2 lane0 = l0+l1+l2+l3
    vaddsd %xmm3, %xmm2, %xmm2     # add scalar tail

    # C[i][j] = alpha*dot + beta*C[i][j]
    vmulsd (%rsp), %xmm2, %xmm2    # alpha * dot
    vmovsd (%r13), %xmm4           # C[i][j]
    vmulsd 8(%rsp), %xmm4, %xmm4   # beta * C[i][j]
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r13)

    add  $8, %r13                  # next C column
    inc  %rbp                      # j++
    cmp  %rbx, %rbp
    jle  .Lj_loop                  # loop while j <= i

    # Next row of A
    lea  (%r12,%rsi,8), %r12
    inc  %rbx                      # i++
    cmp  %rdi, %rbx
    jl   .Li_loop                  # loop while i < n

.Ldone:
    vzeroupper
    add  $16, %rsp
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size syrk, .-syrk
