    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type lu,@function
lu:
    # rdi = n, rsi = A, rdx = ipiv
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = A
    mov     %rdx, %r14          # r14 = ipiv
    xor     %r15, %r15          # r15 = ret = 0

    movapd  abs_mask(%rip), %xmm15

    xor     %rbx, %rbx          # rbx = k = 0

.Lk_loop:
    cmp     %r12, %rbx
    jge     .Ldone

    mov     %r12, %r9
    shl     $3, %r9              # r9 = n*8 (row stride in bytes)

    # pointer to A[k][k]
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    lea     (%r13,%rax,8), %r8   # r8 = &A[k][k]

    movsd   (%r8), %xmm0
    andpd   %xmm15, %xmm0        # maxval = |A[k][k]|
    mov     %rbx, %rbp           # piv = k

    lea     1(%rbx), %rsi        # i = k+1
    mov     %r8, %r10            # moving pointer, starts at &A[k][k]
.Lpiv_loop:
    cmp     %r12, %rsi
    jge     .Lpiv_done
    add     %r9, %r10            # r10 = &A[i][k]
    movsd   (%r10), %xmm1
    andpd   %xmm15, %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Lpiv_next
    movapd  %xmm1, %xmm0
    mov     %rsi, %rbp
.Lpiv_next:
    inc     %rsi
    jmp     .Lpiv_loop
.Lpiv_done:

    mov     %rbp, (%r14,%rbx,8)  # ipiv[k] = piv

    pxor    %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jne     .Lnonzero_pivot

    # zero pivot: interchange and divide nothing, record first k
    test    %r15, %r15
    jnz     .Lk_next
    lea     1(%rbx), %r15
    jmp     .Lk_next

.Lnonzero_pivot:
    cmp     %rbx, %rbp
    je      .Lelim_setup

    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r10  # rowK
    mov     %rbp, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r11  # rowPiv

    xor     %rcx, %rcx
.Lswap_loop:
    cmp     %r12, %rcx
    jge     .Lelim_setup
    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    movsd   %xmm2, (%r10,%rcx,8)
    movsd   %xmm1, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lswap_loop

.Lelim_setup:
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    lea     (%r13,%rax,8), %r8    # r8 = &A[k][k]
    movsd   (%r8), %xmm0          # pivot value

    lea     8(%r8), %r11          # r11 = &A[k][k+1]
    mov     %r8, %r10             # r10 will become &A[i][k]

    mov     %r12, %r8
    sub     %rbx, %r8
    dec     %r8                   # r8 = cnt = n-k-1

    lea     1(%rbx), %rsi         # i = k+1
.Lelim_i_loop:
    cmp     %r12, %rsi
    jge     .Lk_next
    add     %r9, %r10             # r10 = &A[i][k]
    movsd   (%r10), %xmm1
    divsd   %xmm0, %xmm1          # factor = A[i][k] / pivot
    movsd   %xmm1, (%r10)         # store factor

    mov     %r8, %rdx             # j count
    lea     8(%r10), %rdi         # pI = &A[i][k+1]
    mov     %r11, %rcx            # pK = &A[k][k+1]
.Lelim_j_loop:
    test    %rdx, %rdx
    jz      .Lelim_j_done
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rdi), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi)
    add     $8, %rcx
    add     $8, %rdi
    dec     %rdx
    jmp     .Lelim_j_loop
.Lelim_j_done:
    inc     %rsi
    jmp     .Lelim_i_loop

.Lk_next:
    inc     %rbx
    jmp     .Lk_loop

.Ldone:
    mov     %r15, %rax
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lu, .-lu
