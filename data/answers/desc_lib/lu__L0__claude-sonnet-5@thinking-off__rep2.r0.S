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

    # p = k
    movq    %rbx, %r8           # p

    # i = k+1
    leaq    1(%rbx), %r9
.find_pivot:
    cmpq    %r15, %r9
    jge     .pivot_found

    # load A[i*n+k]
    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm0
    andpd   .absmask(%rip), %xmm0

    # load A[p*n+k]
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
    # ipiv[k] = p
    movq    %r8, (%r13,%rbx,8)

    # load A[p*n+k]
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .zero_pivot

    # if p != k, swap rows k and p
    cmpq    %rbx, %r8
    je      .no_swap

    # row k base
    movq    %rbx, %r10
    imulq   %r15, %r10         # k*n
    movq    %r8, %r11
    imulq   %r15, %r11         # p*n

    xor     %rcx, %rcx         # j = 0
.swap_loop:
    cmpq    %r15, %rcx
    jge     .no_swap

    leaq    (%r10,%rcx), %rax  # k*n + j
    leaq    (%r11,%rcx), %rdx  # p*n + j
    movsd   (%r14,%rax,8), %xmm0
    movsd   (%r14,%rdx,8), %xmm1
    movsd   %xmm1, (%r14,%rax,8)
    movsd   %xmm0, (%r14,%rdx,8)

    incq    %rcx
    jmp     .swap_loop

.no_swap:
    # divide column: for i = k+1..n-1: A[i*n+k] /= A[k*n+k]
    movq    %rbx, %r10
    imulq   %r15, %r10
    addq    %rbx, %r10          # index k*n+k
    movsd   (%r14,%r10,8), %xmm2  # pivot value

    leaq    1(%rbx), %r9
.div_loop:
    cmpq    %r15, %r9
    jge     .div_done

    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax          # i*n+k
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
    leaq    1(%rbx), %rbp       # info = k+1

.after_pivot_handling:
    # update trailing submatrix:
    # for i = k+1..n-1: for j = k+1..n-1: A[i*n+j] -= A[i*n+k] * A[k*n+j]
    leaq    1(%rbx), %r9        # i = k+1

    # precompute k row base = k*n
    movq    %rbx, %r12
    imulq   %r15, %r12          # r12 = k*n

.update_i_loop:
    cmpq    %r15, %r9
    jge     .update_done

    # i*n
    movq    %r9, %r10
    imulq   %r15, %r10          # r10 = i*n

    # A[i*n+k]
    movq    %r10, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm3   # scalar aik

    leaq    1(%rbx), %rcx        # j start

    # how many elements remain
    movq    %r15, %r8
    subq    %rcx, %r8            # count = n - (k+1)

    # broadcast aik into ymm
    vbroadcastsd %xmm3, %ymm4

    movq    %rcx, %rdx            # j index runner
    movq    %r8, %r11             # remaining count

    cmpq    $4, %r11
    jl      .tail_loop

.vec_loop:
    cmpq    $4, %r11
    jl      .tail_loop

    # addr of A[i*n+j]
    leaq    (%r10,%rdx), %rax
    vmovupd (%r14,%rax,8), %ymm0
    # addr of A[k*n+j]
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

    leaq    (%r10,%rdx), %rax     # i*n+j
    movsd   (%r14,%rax,8), %xmm0
    leaq    (%r12,%rdx), %rax     # k*n+j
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
