    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv

lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # A base
    mov     %rdx, %r10         # ipiv
    xor     %eax, %eax         # info = 0

    test    %r8, %r8
    jle     .Ldone

    lea     0(,%r8,8), %r11    # row stride in bytes = n*8

    xor     %rbx, %rbx         # k = 0

.Lkloop:
    # ---- find pivot ----
    # rcx = k*n*8 (offset of row k)
    mov     %rbx, %rcx
    imul    %r11, %rcx         # k * (n*8)
    # address of A[k*n+k] = A + rcx + k*8
    lea     (%r9,%rcx), %r12   # r12 = &A[k*n]  (row k base)
    lea     (%r12,%rbx,8), %r13 # r13 = &A[k*n+k]

    mov     %rbx, %rbp         # p = k
    vmovsd  (%r13), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1   # best = |A[k*n+k]|

    lea     1(%rbx), %r14      # i = k+1
    cmp     %r8, %r14
    jge     .Lpivdone
    mov     %r13, %r15         # ptr = &A[i*n+k] for i=k+1 after add
.Lpivloop:
    add     %r11, %r15         # advance one row
    vmovsd  (%r15), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0
    vcomisd %xmm1, %xmm0
    jbe     .Lpivnext
    vmovapd %xmm0, %xmm1
    mov     %r14, %rbp
.Lpivnext:
    inc     %r14
    cmp     %r8, %r14
    jl      .Lpivloop

.Lpivdone:
    mov     %rbp, (%r10,%rbx,8)    # ipiv[k] = p

    # r14 = &A[p*n]  (row p base)
    mov     %rbp, %r14
    imul    %r11, %r14
    add     %r9, %r14

    # pivot value A[p*n+k]
    vmovsd  (%r14,%rbx,8), %xmm2
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm2
    jp      .Lnonzero              # NaN -> treat as != 0
    jne     .Lnonzero

    # pivot == 0
    test    %rax, %rax
    jnz     .Lupdate
    lea     1(%rbx), %rax          # info = k+1
    jmp     .Lupdate

.Lnonzero:
    cmp     %rbp, %rbx
    je      .Lnoswap

    # swap rows k and p, full length n
    xor     %rcx, %rcx             # j = 0
    mov     %r8, %r15
    and     $-2, %r15              # pairs
    test    %r15, %r15
    jz      .Lswap1
.Lswap2:
    vmovupd (%r12,%rcx,8), %xmm3
    vmovupd (%r14,%rcx,8), %xmm4
    vmovupd %xmm4, (%r12,%rcx,8)
    vmovupd %xmm3, (%r14,%rcx,8)
    add     $2, %rcx
    cmp     %r15, %rcx
    jl      .Lswap2
.Lswap1:
    cmp     %r8, %rcx
    jge     .Lnoswap
    vmovsd  (%r12,%rcx,8), %xmm3
    vmovsd  (%r14,%rcx,8), %xmm4
    vmovsd  %xmm4, (%r12,%rcx,8)
    vmovsd  %xmm3, (%r14,%rcx,8)

.Lnoswap:
    # scale column k below diagonal:  A[i*n+k] /= A[k*n+k]
    vmovsd  (%r13), %xmm2          # pivot (now at A[k*n+k])
    lea     1(%rbx), %rcx          # i = k+1
    cmp     %r8, %rcx
    jge     .Lupdate
    mov     %r13, %r15
.Lscale:
    add     %r11, %r15
    vmovsd  (%r15), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lscale

.Lupdate:
    # rank-1 update: for i in k+1..n-1, for j in k+1..n-1:
    #   A[i*n+j] -= A[i*n+k] * A[k*n+j]
    lea     1(%rbx), %rcx          # i = k+1
    cmp     %r8, %rcx
    jge     .Lknext

    mov     %r8, %r15
    sub     %rcx, %r15             # m = n - (k+1)  number of columns in trailing part
    # &A[k*n + k+1]
    lea     8(%r13), %rbp          # rbp = &A[k*n+k+1]  (U row pointer)

    mov     %r13, %r12             # r12 = &A[i*n+k] for i=k (advance before use)

.Liloop:
    add     %r11, %r12             # &A[i*n+k]
    vmovsd  (%r12), %xmm2          # l = A[i*n+k]
    vbroadcastsd %xmm2, %ymm2
    lea     8(%r12), %rdi          # &A[i*n+k+1]

    xor     %rsi, %rsi             # j index 0..m-1
    mov     %r15, %r13             # (temporarily reuse r13) m
    and     $-4, %r13
    test    %r13, %r13
    jz      .Ltail
.Lvec4:
    vmovupd (%rdi,%rsi,8), %ymm0
    vmovupd (%rbp,%rsi,8), %ymm1
    vfnmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%rdi,%rsi,8)
    add     $4, %rsi
    cmp     %r13, %rsi
    jl      .Lvec4
.Ltail:
    cmp     %r15, %rsi
    jge     .Lirow_done
.Ltail1:
    vmovsd  (%rdi,%rsi,8), %xmm0
    vmovsd  (%rbp,%rsi,8), %xmm1
    vfnmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%rdi,%rsi,8)
    inc     %rsi
    cmp     %r15, %rsi
    jl      .Ltail1

.Lirow_done:
    # restore r13 = &A[k*n+k]
    lea     -8(%rbp), %r13
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Liloop

.Lknext:
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lkloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
