.text
.globl lu
.type lu,@function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # A
    movq    %rdx, %r13          # ipiv
    xor     %rbp, %rbp          # info = 0

    xor     %rbx, %rbx          # k = 0
.k_loop:
    cmpq    %r15, %rbx
    jge     .done

    movq    %rbx, %r8           # p = k

    leaq    1(%rbx), %r9        # i = k+1
.find_pivot:
    cmpq    %r15, %r9
    jge     .pivot_found

    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm0
    andpd   .absmask(%rip), %xmm0

    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm1
    andpd   .absmask(%rip), %xmm1

    ucomisd %xmm1, %xmm0
    jbe     .no_update
    movq    %r9, %r8
.no_update:
    incq    %r9
    jmp     .find_pivot

.pivot_found:
    movq    %r8, (%r13,%rbx,8)

    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .zero_pivot

    cmpq    %rbx, %r8
    je      .no_swap

    movq    %rbx, %r10
    imulq   %r15, %r10
    movq    %r8, %r11
    imulq   %r15, %r11

    xor     %rcx, %rcx
.swap_loop:
    cmpq    %r15, %rcx
    jge     .no_swap

    leaq    (%r10,%rcx), %rax
    leaq    (%r11,%rcx), %rdx
    movsd   (%r14,%rax,8), %xmm0
    movsd   (%r14,%rdx,8), %xmm1
    movsd   %xmm1, (%r14,%rax,8)
    movsd   %xmm0, (%r14,%rdx,8)

    incq    %rcx
    jmp     .swap_loop

.no_swap:
    movq    %rbx, %r10
    imulq   %r15, %r10
    addq    %rbx, %r10
    movsd   (%r14,%r10,8), %xmm2

    leaq    1(%rbx), %r9
.div_loop:
    cmpq    %r15, %r9
    jge     .div_done

    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%r14,%rax,8)

    incq    %r9
    jmp     .div_loop
.div_done:
    jmp     .after_pivot_handling

.zero_pivot:
    testq   %rbp, %rbp
    jnz     .after_pivot_handling
    leaq    1(%rbx), %rbp

.after_pivot_handling:
    leaq    1(%rbx), %r9

    movq    %rbx, %r12
    imulq   %r15, %r12

.update_i_loop:
    cmpq    %r15, %r9
    jge     .update_done

    movq    %r9, %r10
    imulq   %r15, %r10

    movq    %r10, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm3

    leaq    1(%rbx), %rcx

    movq    %r15, %r8
    subq    %rcx, %r8

    vbroadcastsd %xmm3, %ymm4

    movq    %rcx, %rdx
    movq    %r8, %r11

    cmpq    $4, %r11
    jl      .tail_loop

.vec_loop:
    cmpq    $4, %r11
    jl      .tail_loop

    leaq    (%r10,%rdx), %rax
    vmovupd (%r14,%rax,8), %ymm0
    leaq    (%r12,%rdx), %rax
    vmovupd (%r14,%rax,8), %ymm1

    vmulpd  %ymm4, %ymm1, %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0

    leaq    (%r10,%rdx), %rax
    vmovupd %ymm0, (%r14,%rax,8)

    addq    $4, %rdx
    subq    $4, %r11
    jmp     .vec_loop

.tail_loop:
    cmpq    $0, %r11
    jle     .update_i_next

    leaq    (%r10,%rdx), %rax
    movsd   (%r14,%rax,8), %xmm0
    leaq    (%r12,%rdx), %rax
    movsd   (%r14,%rax,8), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    leaq    (%r10,%rdx), %rax
    movsd   %xmm0, (%r14,%rax,8)

    incq    %rdx
    decq    %r11
    jmp     .tail_loop

.update_i_next:
    incq    %r9
    jmp     .update_i_loop

.update_done:
    incq    %rbx
    jmp     .k_loop

.done:
    vzeroupper
    movq    %rbp, %rax
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 16
.absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
