    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
# Parameters:
#   rdi = n
#   rsi = A
#   rdx = ipiv

lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack

    movq    %rdi, %r15              # n
    movq    %rsi, %r14              # A
    movq    %rdx, %r13              # ipiv

    xorl    %r12d, %r12d            # info = 0

    xorl    %ebx, %ebx              # k = 0

.Lk_loop:
    cmpq    %r15, %rbx
    jge     .Ldone

    # Find pivot: p = max |A[i][k]| for i >= k
    movq    %rbx, %r8               # i = k
    leaq    (%r14,%rbx,8), %r9      # base pointer for column k

    movsd   (%r9), %xmm0            # current max abs value
    andpd   .Lneg_mask(%rip), %xmm0 # abs
    movq    %rbx, %rcx              # p = k

    leaq    1(%rbx), %r10           # i = k+1
    cmpq    %r15, %r10
    jge     .Lpivot_done

.Lpivot_loop:
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r11
    movsd   (%r11,%rbx,8), %xmm1
    andpd   .Lneg_mask(%rip), %xmm1

    comisd  %xmm0, %xmm1
    jbe     .Lpivot_next

    movsd   %xmm1, %xmm0
    movq    %r10, %rcx              # p = i

.Lpivot_next:
    incq    %r10
    cmpq    %r15, %r10
    jl      .Lpivot_loop

.Lpivot_done:
    movq    %rcx, (%r13,%rbx,8)     # ipiv[k] = p

    # Check if A[p][k] != 0
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r11
    movsd   (%r11,%rbx,8), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je      .Lzero_pivot

    # Swap rows k and p if k != p
    cmpq    %rbx, %rcx
    je      .Lno_swap

    # swap row k and row p
    xorl    %r12d, %r12d            # j = 0
.Lswap_loop:
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r8
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r9

    movsd   (%r8,%r12,8), %xmm0
    movsd   (%r9,%r12,8), %xmm1
    movsd   %xmm1, (%r8,%r12,8)
    movsd   %xmm0, (%r9,%r12,8)

    incq    %r12
    cmpq    %r15, %r12
    jl      .Lswap_loop

.Lno_swap:
    # Scale column k below pivot
    leaq    1(%rbx), %r10           # i = k+1
    cmpq    %r15, %r10
    jge     .Lscale_done

    # A[k][k]
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r8
    movsd   (%r8,%rbx,8), %xmm4     # pivot

.Lscale_loop:
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r9
    movsd   (%r9,%rbx,8), %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, (%r9,%rbx,8)

    incq    %r10
    cmpq    %r15, %r10
    jl      .Lscale_loop

.Lscale_done:
    jmp     .Lupdate

.Lzero_pivot:
    testq   %r12, %r12
    jnz     .Lupdate
    leaq    1(%rbx), %r12           # info = k+1

.Lupdate:
    # Update trailing submatrix
    leaq    1(%rbx), %r10           # i = k+1
    cmpq    %r15, %r10
    jge     .Lnext_k

.Lupdate_i:
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r9      # row i

    movsd   (%r9,%rbx,8), %xmm6     # A[i][k]

    leaq    1(%rbx), %r11           # j = k+1
    cmpq    %r15, %r11
    jge     .Lupdate_i_next

.Lupdate_j:
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r8      # row k

    movsd   (%r8,%r11,8), %xmm7     # A[k][j]
    mulsd   %xmm6, %xmm7
    movsd   (%r9,%r11,8), %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, (%r9,%r11,8)

    incq    %r11
    cmpq    %r15, %r11
    jl      .Lupdate_j

.Lupdate_i_next:
    incq    %r10
    cmpq    %r15, %r10
    jl      .Lupdate_i

.Lnext_k:
    incq    %rbx
    jmp     .Lk_loop

.Ldone:
    movq    %r12, %rax

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lneg_mask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
    .text
.size lu, .-lu
