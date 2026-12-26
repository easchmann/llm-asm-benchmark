    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # ipiv
    xorq    %rbx, %rbx        # info = 0
    xorq    %r15, %r15        # k = 0

.Lk_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    movq    %r15, %r10              # p = k
    movq    %r15, %rax
    imulq   %r12, %rax              # rax = k*n
    leaq    (%rax,%r15), %rcx       # rcx = k*n + k
    leaq    (%r13,%rcx,8), %rdi     # &A[k*n+k]
    movsd   (%rdi), %xmm2
    movapd  %xmm2, %xmm3
    andpd   abs_mask(%rip), %xmm3   # xmm3 = fabs(current pivot val)

    leaq    1(%r15), %r9            # i = k+1
.Lpivot_loop:
    cmpq    %r12, %r9
    jge     .Lpivot_done
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r15, %rax              # idx = i*n+k
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    movapd  %xmm0, %xmm1
    andpd   abs_mask(%rip), %xmm1
    comisd  %xmm3, %xmm1
    jbe     .Lpivot_next
    movq    %r9, %r10
    movapd  %xmm1, %xmm3
.Lpivot_next:
    incq    %r9
    jmp     .Lpivot_loop
.Lpivot_done:

    movq    %r10, (%r14,%r15,8)     # ipiv[k] = p

    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r15, %rax              # idx = p*n+k
    leaq    (%r13,%rax,8), %rdi
    movsd   (%rdi), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero_pivot

    cmpq    %r15, %r10
    je      .Lno_swap

    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rcx      # row k base
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdx      # row p base

    xorq    %r11, %r11
.Lswap_loop:
    cmpq    %r12, %r11
    jge     .Lswap_done
    movsd   (%rcx,%r11,8), %xmm0
    movsd   (%rdx,%r11,8), %xmm1
    movsd   %xmm1, (%rcx,%r11,8)
    movsd   %xmm0, (%rdx,%r11,8)
    incq    %r11
    jmp     .Lswap_loop
.Lswap_done:

.Lno_swap:
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax              # idx = k*n+k
    leaq    (%r13,%rax,8), %rdi
    movsd   (%rdi), %xmm4

    leaq    1(%r15), %r9
.Ldiv_loop:
    cmpq    %r12, %r9
    jge     .Ldiv_done
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%rcx)
    incq    %r9
    jmp     .Ldiv_loop
.Ldiv_done:
    jmp     .Lupdate

.Lzero_pivot:
    testq   %rbx, %rbx
    jnz     .Lupdate
    leaq    1(%r15), %rbx

.Lupdate:
    leaq    1(%r15), %r9
.Lup_i_loop:
    cmpq    %r12, %r9
    jge     .Lup_i_done

    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r15, %rax              # idx = i*n+k
    leaq    (%r13,%rax,8), %rdi
    movsd   (%rdi), %xmm4

    movq    %r9, %rax
    imulq   %r12, %rax              # i*n
    leaq    (%r13,%rax,8), %r8      # row i base

    movq    %r15, %rcx
    imulq   %r12, %rcx              # k*n
    leaq    (%r13,%rcx,8), %rsi     # row k base

    leaq    1(%r15), %r11
.Lup_j_loop:
    cmpq    %r12, %r11
    jge     .Lup_j_done
    movsd   (%r8,%r11,8), %xmm0
    movsd   (%rsi,%r11,8), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .Lup_j_loop
.Lup_j_done:

    incq    %r9
    jmp     .Lup_i_loop
.Lup_i_done:

    incq    %r15
    jmp     .Lk_loop

.Ldone:
    movq    %rbx, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq
    .size   lu, .-lu
