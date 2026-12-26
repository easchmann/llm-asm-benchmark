#include <stddef.h>

.text
.align 16
.globl trmm
.type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    test    %rdi, %rdi
    jle     .Lreturn
    test    %rsi, %rsi
    jle     .Lreturn

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # r15 = m
    mov     %rsi, %r14          # r14 = n
    mov     %rdx, %r12          # r12 = A
    mov     %rcx, %r13          # r13 = B

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    xor     %rbp, %rbp          # i = 0
.Louter_i:
    mov     %rbp, %rbx          # k = i
.Linner_k:
    # Load A[k,i]
    mov     %rbx, %rax
    imul    %r15, %rax          # k * m
    add     %rbp, %rax          # + i
    sal     $3, %rax            # * 8
    vmovsd  (%r12,%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1   # broadcast A[k,i]

    # B[k,:] starts at B + (k*n + 0)*8
    mov     %rbx, %rax
    imul    %r14, %rax          # k * n
    sal     $3, %rax            # * 8
    lea     (%r13,%rax), %r8    # r8 = &B[k,0]

    # B[i,:] starts at B + (i*n + 0)*8
    mov     %rbp, %rax
    imul    %r14, %rax          # i * n
    sal     $3, %rax            # * 8
    lea     (%r13,%rax), %r9    # r9 = &B[i,0]

    mov     %r14, %rcx          # remaining columns
    xor     %rax, %rax          # column offset

.Lvec_loop:
    cmp     $4, %rcx
    jl      .Lscalar_loop

    vmovupd (%r8,%rax), %ymm2           # load B[k, j:j+3]
    vfmadd231pd (%r9,%rax), %ymm1, %ymm2 # B[k] += A[k,i] * B[i]
    vmovupd %ymm2, (%r8,%rax)           # store B[k, j:j+3]

    add     $32, %rax
    sub     $4, %rcx
    jmp     .Lvec_loop

.Lscalar_loop:
    test    %rcx, %rcx
    jz      .Lnext_k

    vmovsd  (%r8,%rax), %xmm2
    vfmadd231sd (%r9,%rax), %xmm1, %xmm2
    vmovsd  %xmm2, (%r8,%rax)

    add     $8, %rax
    dec     %rcx
    jmp     .Lscalar_loop

.Lnext_k:
    inc     %rbx
    cmp     %r15, %rbx
    jl      .Linner_k

    # Now handle k == i (diagonal, multiply by alpha)
    # B[i,:] *= alpha
    mov     %rbp, %rax
    imul    %r14, %rax
    sal     $3, %rax
    lea     (%r13,%rax), %r8

    mov     %r14, %rcx
    xor     %rax, %rax

.Ldiag_vec:
    cmp     $4, %rcx
    jl      .Ldiag_scalar

    vmovupd (%r8,%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax)

    add     $32, %rax
    sub     $4, %rcx
    jmp     .Ldiag_vec

.Ldiag_scalar:
    test    %rcx, %rcx
    jz      .Lnext_i

    vmovsd  (%r8,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax)

    add     $8, %rax
    dec     %rcx
    jmp     .Ldiag_scalar

.Lnext_i:
    inc     %rbp
    cmp     %r15, %rbp
    jl      .Louter_i

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx

.Lreturn:
    vzeroupper
    ret

.size trmm, .-trmm
