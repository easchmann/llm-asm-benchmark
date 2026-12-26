    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register usage inside the algorithm:
#   r8  = n
#   r9  = A base
#   r10 = ipiv base
#   r11 = row stride in bytes = 8*n
#   rbx = k (current column)
#   r14 = &A[k*n]      (base of row k)
#   r15 = &A[k*n + k]  (pivot element of column k)
#   rax = result
lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8                   # n
    mov     %rsi, %r9                   # A
    mov     %rdx, %r10                  # ipiv

    xor     %eax, %eax                  # result = 0
    test    %r8, %r8
    jle     .Ldone

    lea     0(,%r8,8), %r11             # stride = n*8
    xor     %ebx, %ebx                  # k = 0

#=============================== column loop ===============================
.Lkloop:
    mov     %rbx, %r13
    imul    %r11, %r13                  # k * stride
    lea     (%r9,%r13), %r14            # &A[k*n]
    lea     (%r14,%rbx,8), %r15         # &A[k*n + k]

    #------------------- find pivot row p in [k, n-1] -------------------
    mov     %rbx, %rcx                  # i = k
    mov     %rbx, %r12                  # p = k
    vxorpd  %xmm1, %xmm1, %xmm1         # best = +0.0
    vmovapd .LC_absmask(%rip), %xmm2
    mov     %r15, %rsi                  # ptr = &A[i*n + k]

.Lpivloop:
    vmovsd  (%rsi), %xmm0
    vandpd  %xmm2, %xmm0, %xmm0         # |A[i*n + k]|
    vcomisd %xmm1, %xmm0                # strictly greater keeps first max
    jbe     .Lpivnext
    vmovapd %xmm0, %xmm1
    mov     %rcx, %r12
.Lpivnext:
    add     %r11, %rsi
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lpivloop

    mov     %r12, (%r10,%rbx,8)         # ipiv[k] = p

    #------------------- zero column -> singular -------------------
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm1
    jp      .Lnotzero                   # NaN magnitude: treat as non-zero
    jne     .Lnotzero
    test    %rax, %rax
    jnz     .Lnextk
    lea     1(%rbx), %rax               # remember first singular column + 1
    jmp     .Lnextk

.Lnotzero:
    #------------------- swap rows k and p (all n columns) -------------------
    cmp     %rbx, %r12
    je      .Lnoswap
    mov     %r12, %r13
    imul    %r11, %r13
    lea     (%r9,%r13), %rsi            # &A[p*n]
    mov     %r14, %rdi                  # &A[k*n]
    xor     %ecx, %ecx                  # j = 0
    mov     %r8, %rbp
    and     $-4, %rbp                   # n & ~3
    jz      .Lswaptail
.Lswap4:
    vmovupd (%rdi,%rcx,8), %ymm0
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    vmovupd %ymm0, (%rsi,%rcx,8)
    add     $4, %rcx
    cmp     %rbp, %rcx
    jl      .Lswap4
.Lswaptail:
    cmp     %r8, %rcx
    jge     .Lnoswap
.Lswap1:
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    vmovsd  %xmm0, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lswap1

.Lnoswap:
    #------------------- scale column k below diagonal and rank-1 update ----
    lea     1(%rbx), %rcx               # i = k + 1
    cmp     %r8, %rcx
    jge     .Lnextk                     # last row: nothing below

    mov     %r8, %rbp
    sub     %rcx, %rbp                  # trailing columns = n - (k+1)

    vmovsd  (%r15), %xmm3               # pivot A[k][k]
    lea     8(%r15), %r13               # &A[k][k+1]  (source row)
    lea     (%r15,%r11), %rsi           # &A[(k+1)][k]

.Lrowloop:
    vmovsd  (%rsi), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0         # l = A[i][k] / pivot
    vmovsd  %xmm0, (%rsi)
    test    %rbp, %rbp
    jz      .Lrownext

    vbroadcastsd %xmm0, %ymm5           # splat l
    lea     8(%rsi), %rdi               # &A[i][k+1]  (destination row)
    xor     %edx, %edx                  # j = 0
    mov     %rbp, %r12
    and     $-4, %r12
    jz      .Lcoltail
.Lcol4:
    vmovupd (%rdi,%rdx,8), %ymm0
    vmovupd (%r13,%rdx,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)
    add     $4, %rdx
    cmp     %r12, %rdx
    jl      .Lcol4
.Lcoltail:
    cmp     %rbp, %rdx
    jge     .Lrownext
.Lcol1:
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%r13,%rdx,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    inc     %rdx
    cmp     %rbp, %rdx
    jl      .Lcol1

.Lrownext:
    add     %r11, %rsi                  # next row down
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lrowloop

.Lnextk:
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
