    .text
    .globl lu
lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r10         # n
    movq    %rsi, %r11         # A
    movq    %rdx, %r9          # ipiv
    xorl    %r15d, %r15d       # info = 0

    # k loop: rbx = k
    xorl    %ebx, %ebx
.Lk_loop:
    cmpq    %r10, %rbx
    jge     .Ldone

    # find pivot p
    movq    %rbx, %r12         # p = k
    movq    %rbx, %r13
    incq    %r13               # i = k+1

    # compute index for A[k*n+k]
    movq    %r10, %rax
    imulq   %rbx, %rax
    addq    %rbx, %rax
    movq    %rax, %rcx

    movsd   (%r11,%rcx,8), %xmm0
    andpd   .Labs_mask(%rip), %xmm0   # |A[k*n+k]|

.Li_loop:
    cmpq    %r10, %r13
    jge     .Lpivot_found

    # compute i*n+k
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movsd   (%r11,%rax,8), %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    ucomisd %xmm0, %xmm1
    jbe     .Lskip_update
    movq    %r13, %r12         # p = i
    movsd   %xmm1, %xmm0       # update max abs
.Lskip_update:
    incq    %r13
    jmp     .Li_loop

.Lpivot_found:
    # ipiv[k] = p
    movq    %r12, (%r9,%rbx,8)

    # check A[p*n+k] != 0
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movsd   (%r11,%rax,8), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je      .Lzero_pivot

    # if p != k, swap rows
    cmpq    %rbx, %r12
    je      .Lno_swap

    # swap rows
    xorl    %r14d, %r14d       # j = 0
    movq    %rbx, %rax
    imulq   %r10, %rax
    movq    %rax, %r8          # k*n
    movq    %r12, %rax
    imulq   %r10, %rax
    movq    %rax, %rdi         # p*n

.Lswap_loop:
    cmpq    %r10, %r14
    jge     .Lno_swap

    movq    %r8, %rax
    addq    %r14, %rax
    movsd   (%r11,%rax,8), %xmm4
    movq    %rdi, %rax
    addq    %r14, %rax
    movsd   (%r11,%rax,8), %xmm5
    movq    %r8, %rax
    addq    %r14, %rax
    movsd   %xmm5, (%r11,%rax,8)
    movq    %rdi, %rax
    addq    %r14, %rax
    movsd   %xmm4, (%r11,%rax,8)

    incq    %r14
    jmp     .Lswap_loop

.Lno_swap:
    # divide column below diagonal
    movq    %rbx, %r13
    incq    %r13               # i = k+1
    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    movsd   (%r11,%rax,8), %xmm6   # A[k*n+k]

    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    movq    %rax, %rcx

.Ldiv_loop:
    cmpq    %r10, %r13
    jge     .Lupdate_start

    movsd   (%r11,%rcx,8), %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%r11,%rcx,8)

    incq    %r13
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    movq    %rax, %rcx
    jmp     .Ldiv_loop

    jmp     .Lupdate_start

.Lzero_pivot:
    testq   %r15, %r15
    jne     .Lupdate_start
    leaq    1(%rbx), %r15

.Lupdate_start:
    movq    %rbx, %r13
    incq    %r13               # i = k+1

.Li_update_loop:
    cmpq    %r10, %r13
    jge     .Lnext_k

    # A[i*n+k]
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    movsd   (%r11,%rax,8), %xmm8

    # j = k+1
    movq    %rbx, %r14
    incq    %r14

    # k*n
    movq    %rbx, %rax
    imulq   %r10, %rax
    movq    %rax, %rcx

    # i*n
    movq    %r13, %rax
    imulq   %r10, %rax
    movq    %rax, %r8

.Lj_update_loop:
    cmpq    %r10, %r14
    jge     .Lnext_i

    # A[i*n+j]
    movq    %r8, %rax
    addq    %r14, %rax
    movsd   (%r11,%rax,8), %xmm9

    # A[k*n+j]
    movq    %rcx, %rax
    addq    %r14, %rax
    movsd   (%r11,%rax,8), %xmm10

    mulsd   %xmm8, %xmm10
    subsd   %xmm10, %xmm9
    movq    %r8, %rax
    addq    %r14, %rax
    movsd   %xmm9, (%r11,%rax,8)

    incq    %r14
    jmp     .Lj_update_loop

.Lnext_i:
    incq    %r13
    jmp     .Li_update_loop

.Lnext_k:
    incq    %rbx
    jmp     .Lk_loop

.Ldone:
    movq    %r15, %rax
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Labs_mask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
