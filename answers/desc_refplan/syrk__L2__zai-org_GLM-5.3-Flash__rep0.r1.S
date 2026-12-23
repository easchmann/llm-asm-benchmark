# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C = alpha * A * A^T + beta * C on the lower triangle (j <= i) of C.
# System V: %rdi=n  %rsi=m  %xmm0=alpha  %xmm1=beta  %rdx=C  %rcx=A

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbx
    mov     %rsi, %rbx              # rbx = m & ~3 (length of vector part)
    and     $-4, %rbx
    mov     %rdx, %r9               # r9 = current row of C (row i)
    mov     %rcx, %r8               # r8 = A row i
    xor     %edx, %edx              # rdx = i = 0 (C base saved in r9)
.Li_loop:
    xor     %r11d, %r11d            # j = 0
    mov     %rcx, %r10              # r10 = A row j (starts at base A)
.Lj_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xor     %eax, %eax              # k = 0
.Lvec:
    cmp     %rbx, %rax
    jae     .Lreduce
    vmovups (%r8,%rax,8), %ymm3     # A[i][k..k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3   # * A[j][k..k+3]
    vaddpd  %ymm3, %ymm2, %ymm2     # lane c accumulates k = c (mod 4)
    add     $4, %rax
    jmp     .Lvec
.Lreduce:                           # reduce the 4 lanes to one scalar
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = {l2, l3}
    vaddpd  %xmm2, %xmm3, %xmm3     # xmm3 = {l0+l2, l1+l3}
    vhaddpd %xmm3, %xmm3, %xmm4     # xmm4 low = (l0+l2)+(l1+l3) = full sum
.Ltail:
    cmp     %rsi, %rax              # scalar tail: k < m
    jae     .Lstore
    vmovsd  (%r8,%rax,8), %xmm3     # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3   # * A[j][k]
    vaddsd  %xmm3, %xmm4, %xmm4
    inc     %rax
    jmp     .Ltail
.Lstore:
    vmulsd  %xmm0, %xmm4, %xmm6     # alpha * dot
    vmovsd  (%r9,%r11,8), %xmm5     # C[i][j]
    vmulsd  %xmm1, %xmm5, %xmm5     # beta * C[i][j]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%r11,8)     # store only C[i][j] (64-bit store)
    lea     (%r10,%rsi,8), %r10     # advance A row j by 8*m
    inc     %r11
    cmp     %rdx, %r11
    jle     .Lj_loop                # j <= i keeps lower triangle + diagonal
    lea     (%r8,%rsi,8), %r8       # advance A row i by 8*m
    lea     (%r9,%rdi,8), %r9       # advance C row by 8*n
    inc     %rdx
    cmp     %rdi, %rdx
    jl      .Li_loop
    vzeroupper
    pop     %rbx
    ret
    .size   syrk, .-syrk
