# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Computes C = alpha * A * A^T + beta * C on the lower triangle (j <= i).
# System V: %rdi=n  %rsi=m  %xmm0=alpha  %xmm1=beta  %rdx=C  %rcx=A

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbx
    mov     %rsi, %rbx              # rbx = m & ~3  (vector part length)
    and     $-4, %rbx
    mov     %rdx, %r9               # r9 = current C row (row i)
    mov     %rcx, %r8               # r8 = A row i (base + i*8m, advanced below)
    xor     %edx, %edx              # rdx = i = 0 (C base no longer needed)
.Li_loop:
    xor     %r11d, %r11d            # j = 0
    mov     %rcx, %r10              # r10 = A row j = base A
.Lj_loop:
    vxorps  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xor     %eax, %eax              # k = 0
.Lvec:
    cmp     %rbx, %rax
    jae     .Lscale
    vmovups (%r8,%rax,8), %ymm3     # A[i][k..k+7]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2     # lane c sums k ~= c (mod 8)
    add     $4, %rax
    jmp     .Lvec
.Lscale:                            # reduce 8 lanes to one scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3     # lanes: l0+h0, l1+h1, l2+h2, l3+h3
    vhaddpd %xmm3, %xmm3, %xmm4     # lanes: l0+h0+l1+h1, l2+h2+l3+h3
    vhaddpd %xmm4, %xmm4, %xmm4     # xmm4[63:0] = full dot product
.Ltail:
    cmp     %rsi, %rax
    jae     .Lstore
    vmovsd  (%r8,%rax,8), %xmm3     # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3   # * A[j][k]
    vaddsd  %xmm3, %xmm4, %xmm4
    inc     %rax
    jmp     .Ltail
.Lstore:
    vmulpd  %xmm0, %xmm4, %xmm6     # alpha * dot
    vmovsd  (%r9,%r11,8), %xmm5     # C[i][j]
    vmulpd  %xmm1, %xmm5, %xmm5     # beta * C[i][j]
    vaddpd  %xmm6, %xmm5, %xmm5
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
