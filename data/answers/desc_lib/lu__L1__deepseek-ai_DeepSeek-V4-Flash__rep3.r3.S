.text
.globl lu
.type lu, @function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    %rdx, %r14              # ipiv
    xorl    %r15d, %r15d            # info = 0

    # k = 0
    xorl    %ebx, %ebx

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Find pivot: p = argmax |A[i][k]| for i >= k
    movq    %rbx, %r8               # i = k
    movq    %rbx, %rcx              # p = k

    # A[k][k]
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9,%rbx,8), %xmm0
    andpd   .Labs_mask(%rip), %xmm0 # abs value

    movq    %rbx, %r10
    incq    %r10                    # i = k+1

.Lpivot_loop:
    cmpq    %r12, %r10
    jge     .Lpivot_done

    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9,%rbx,8), %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    comisd  %xmm0, %xmm1
    jbe     .Lpivot_next

    movsd   %xmm1, %xmm0
    movq    %r10, %rcx              # p = i

.Lpivot_next:
    incq    %r10
    jmp     .Lpivot_loop

.Lpivot_done:
    movq    %rcx, (%r14,%rbx,8)     # ipiv[k] = p

    # Check if A[p][k] != 0
    movq    %rcx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9,%rbx,8), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jne     .Lnonzero_pivot

    # Zero pivot
    testq   %r15, %r15
    jnz     .Lskip_update
    leaq    1(%rbx), %r15           # info = k+1
    jmp     .Lskip_update

.Lnonzero_pivot:
    # Swap rows k and p if k != p
    cmpq    %rbx, %rcx
    je      .Lno_swap

    # Swap row k and row p
    xorl    %r8d, %r8d              # j = 0
.Lswap_loop:
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movq    %rcx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r10

    movsd   (%r9,%r8,8), %xmm0
    movsd   (%r10,%r8,8), %xmm1
    movsd   %xmm1, (%r9,%r8,8)
    movsd   %xmm0, (%r10,%r8,8)

    incq    %r8
    cmpq    %r12, %r8
    jl      .Lswap_loop

.Lno_swap:
    # Scale column k below pivot
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9,%rbx,8), %xmm4     # pivot

    leaq    1(%rbx), %r10           # i = k+1
    cmpq    %r12, %r10
    jge     .Lscale_done

.Lscale_loop:
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9,%rbx,8), %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, (%r9,%rbx,8)

    incq    %r10
    cmpq    %r12, %r10
    jl      .Lscale_loop

.Lscale_done:

    # Update trailing submatrix
    leaq    1(%rbx), %r10           # i = k+1
    cmpq    %r12, %r10
    jge     .Lnext_k

.Lupdate_i:
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9      # row i

    movsd   (%r9,%rbx,8), %xmm6     # A[i][k]

    leaq    1(%rbx), %r11           # j = k+1
    cmpq    %r12, %r11
    jge     .Lupdate_i_next

.Lupdate_j:
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r8      # row k

    movsd   (%r8,%r11,8), %xmm7     # A[k][j]
    mulsd   %xmm6, %xmm7
    movsd   (%r9,%r11,8), %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, (%r9,%r11,8)

    incq    %r11
    cmpq    %r12, %r11
    jl      .Lupdate_j

.Lupdate_i_next:
    incq    %r10
    cmpq    %r12, %r10
    jl      .Lupdate_i

.Lskip_update:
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
.text
.size lu, .-lu
