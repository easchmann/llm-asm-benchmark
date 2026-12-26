# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B := alpha * A^T * B, where A is unit lower triangular (m x m,
# row-major), B is m x n (row-major), A^T is unit upper triangular.
#
# (A^T * B)[i][j] = B[i][j] + sum_{k>i} A[k][i] * B[k][j]
#
# Processing i from 0 to m-1 (increasing) is safe because the update of
# row i only reads rows k > i of B, which have not yet been overwritten.
#
# SysV AMD64 calling convention:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

.globl trmm
.text
.type trmm,@function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov  %rdi, %r8          # r8 = m
    mov  %rsi, %r9          # r9 = n
    mov  %rdx, %r10         # r10 = A
    mov  %rcx, %r11         # r11 = B

    lea  (,%r9,8), %r15     # r15 = n*8  (B row stride in bytes)
    lea  (,%r8,8), %r14     # r14 = m*8  (A row stride in bytes)

    vbroadcastsd %xmm0, %ymm0   # ymm0 = {alpha,alpha,alpha,alpha}

    xor  %rax, %rax         # i = 0
    mov  %r11, %r12         # r12 = rowBi ptr = B + i*n*8  (i=0 -> B)

i_loop:
    cmp  %rax, %r8
    jle  i_done             # exit when m <= i

    lea  1(%rax), %rbx          # k = i+1
    lea  (%r12,%r15,1), %r13    # r13 = rowBk ptr = rowBi + n*8  (row k=i+1)

    # rbp = A + k*m*8 + i*8   (address of A[k][i])
    mov  %rbx, %rbp
    imul %r8, %rbp
    shl  $3, %rbp
    add  %r10, %rbp
    lea  (%rbp,%rax,8), %rbp

k_loop:
    cmp  %rbx, %r8
    jle  k_done              # exit when m <= k

    vmovsd       (%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1    # ymm1 = {a,a,a,a}, a = A[k][i]

    xor  %rdx, %rdx          # j = 0

j_vec_loop:
    mov  %r9, %rsi
    sub  %rdx, %rsi           # rsi = n - j
    cmp  $4, %rsi
    jl   j_tail_prep

    vmovupd (%r12,%rdx,8), %ymm2    # rowBi[j..j+3]
    vmovupd (%r13,%rdx,8), %ymm3    # rowBk[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdx,8)

    add  $4, %rdx
    jmp  j_vec_loop

j_tail_prep:
    cmp  %r9, %rdx
    jge  j_tail_done

j_tail_loop:
    vmovsd (%r12,%rdx,8), %xmm2
    vmovsd (%r13,%rdx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rdx,8)
    inc  %rdx
    cmp  %r9, %rdx
    jl   j_tail_loop

j_tail_done:
    add  %r14, %rbp          # next A row
    add  %r15, %r13          # next B row (k+1)
    inc  %rbx
    jmp  k_loop

k_done:
    # scale rowBi[0..n-1] by alpha
    xor  %rdx, %rdx

scale_vec_loop:
    mov  %r9, %rsi
    sub  %rdx, %rsi
    cmp  $4, %rsi
    jl   scale_tail_prep

    vmovupd (%r12,%rdx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdx,8)
    add  $4, %rdx
    jmp  scale_vec_loop

scale_tail_prep:
    cmp  %r9, %rdx
    jge  scale_tail_done

scale_tail_loop:
    vmovsd (%r12,%rdx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rdx,8)
    inc  %rdx
    cmp  %r9, %rdx
    jl   scale_tail_loop

scale_tail_done:
    add  %r15, %r12          # advance to next rowBi
    inc  %rax
    jmp  i_loop

i_done:
    pop  %rbp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.size trmm, .-trmm
