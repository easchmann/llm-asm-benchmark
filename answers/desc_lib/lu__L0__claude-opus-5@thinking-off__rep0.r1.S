    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register allocation (callee-saved for the duration):
#   rbx = k
#   r8  = n
#   r9  = A base
#   r10 = ipiv base
#   r11 = row stride in bytes (n*8)
#   r14 = &A[k*n]   (base of row k, recomputed each k)
#   rax = info
# Scratch: rcx, rdx, rsi, rdi, r12, r13, r15

lu:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # A
    mov     %rdx, %r10              # ipiv
    xor     %eax, %eax              # info = 0

    test    %r8, %r8
    jle     .Ldone

    lea     0(,%r8,8), %r11         # stride = n*8

    xor     %ebx, %ebx              # k = 0
    mov     %r9, %r14               # &A[0*n]

.Lk_loop:
    # ---------------- pivot search ----------------
    # rsi = &A[k*n + k] ; walk down with stride
    lea     (%r14,%rbx,8), %rsi
    mov     %rbx, %r12              # p = k
    vmovsd  (%rsi), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0     # best = |A[k*n+k]|

    lea     1(%rbx), %r13           # i = k+1
    mov     %rsi, %r15              # running ptr = &A[k*n+k]
    cmp     %r8, %r13
    jge     .Lpiv_done
.Lpiv_loop:
    add     %r11, %r15              # &A[i*n+k]
    vmovsd  (%r15), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1
    vcmpsd  $0x1e, %xmm0, %xmm1, %xmm2        # xmm1 > xmm0 ?
    vmovmskpd %xmm2, %ecx
    test    $1, %ecx
    je      .Lpiv_next
    vmovapd %xmm1, %xmm0
    mov     %r13, %r12              # p = i
.Lpiv_next:
    inc     %r13
    cmp     %r8, %r13
    jl      .Lpiv_loop
.Lpiv_done:

    mov     %r12, (%r10,%rbx,8)     # ipiv[k] = p

    # r15 = &A[p*n]
    mov     %r12, %r15
    imul    %r11, %r15
    add     %r9, %r15

    vxorpd  %xmm3, %xmm3, %xmm3
    vmovsd  (%r15,%rbx,8), %xmm4    # A[p*n+k]
    vucomisd %xmm3, %xmm4
    jp      .Lnonzero               # NaN -> != 0
    je      .Lzero_pivot

.Lnonzero:
    cmp     %rbx, %r12
    je      .Lnoswap
    # ---------------- swap rows k and p (full length n) ----------------
    xor     %rcx, %rcx
.Lswap_loop:
    vmovsd  (%r14,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vmovsd  %xmm1, (%r14,%rcx,8)
    vmovsd  %xmm0, (%r15,%rcx,8)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lswap_loop
.Lnoswap:

    # ---------------- scale column k below diagonal ----------------
    vmovsd  (%r14,%rbx,8), %xmm5    # pivot (after swap)
    lea     1(%rbx), %rcx           # i = k+1
    cmp     %r8, %rcx
    jge     .Lupdate
    lea     (%r14,%rbx,8), %r15     # &A[k*n+k]
.Lscale_loop:
    add     %r11, %r15              # &A[i*n+k]
    vmovsd  (%r15), %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lscale_loop
    jmp     .Lupdate

.Lzero_pivot:
    test    %rax, %rax
    jne     .Lupdate
    lea     1(%rbx), %rax           # info = k+1

.Lupdate:
    # ---------------- trailing submatrix update ----------------
    # for i = k+1 .. n-1:
    #     l = A[i*n+k]
    #     for j = k+1 .. n-1: A[i*n+j] -= l * A[k*n+j]
    lea     1(%rbx), %r12           # i = k+1
    cmp     %r8, %r12
    jge     .Lk_next

    mov     %r8, %r13
    sub     %r12, %r13              # cnt = n - k - 1   (>= 1 here)

    lea     (%r14,%r12,8), %r15     # krow = &A[k*n + k+1]

    mov     %r12, %rcx
    imul    %r11, %rcx
    add     %r9, %rcx               # rcx = &A[i*n], i = k+1

.Li_loop:
    vbroadcastsd (%rcx,%rbx,8), %ymm7   # l = A[i*n+k]
    lea     (%rcx,%r12,8), %rdi         # &A[i*n + k+1]
    mov     %r15, %rsi                  # &A[k*n + k+1]
    mov     %r13, %rdx                  # j count

    cmp     $4, %rdx
    jl      .Lj_tail
.Lj_vec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm7, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rdx
    cmp     $4, %rdx
    jge     .Lj_vec

.Lj_tail:
    test    %rdx, %rdx
    jle     .Li_next
.Lj_tail_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jnz     .Lj_tail_loop

.Li_next:
    add     %r11, %rcx              # next row base
    inc     %r12
    cmp     %r8, %r12
    jl      .Li_loop

.Lk_next:
    add     %r11, %r14              # advance row-k base
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lk_loop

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

    .section .note.GNU-stack,"",@progbits
