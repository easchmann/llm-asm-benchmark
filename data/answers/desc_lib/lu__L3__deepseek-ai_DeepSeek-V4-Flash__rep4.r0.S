    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
#   n   -> %rdi
#   A   -> %rsi
#   ipiv-> %rdx
lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack

    movq    %rdi, %r12         # n
    movq    %rsi, %r13         # A
    movq    %rdx, %r14         # ipiv

    xorl    %r15d, %r15d       # return value = 0 (no zero pivot found yet)

    xorl    %ebx, %ebx         # k = 0
.Lloop_k:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Find pivot: row p in [k, n-1] with max |A[p*n + k]|
    movq    %rbx, %rcx         # row counter p
    movq    %rbx, %r8          # pivot row = k initially
    movsd   .Lzero(%rip), %xmm0   # max_abs = 0.0
    movq    %rbx, %r9          # p = k
    # row index = p*n + k
.Lfind_pivot:
    # compute offset = p*n + k
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %rax
    movsd   (%rax), %xmm1
    andpd   .Labsmask(%rip), %xmm1   # |value|
    ucomisd %xmm0, %xmm1
    jbe     .Lnot_greater
    movsd   %xmm1, %xmm0
    movq    %rcx, %r9          # pivot row
.Lnot_greater:
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lfind_pivot

    # store pivot row in ipiv[k]
    movq    %r9, (%r14,%rbx,8)

    # if pivot value == 0:
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jne     .Lpivot_nonzero
    # pivot zero: record k+1 if not already recorded
    testq   %r15, %r15
    jne     .Lskip_zero
    leaq    1(%rbx), %r15      # first zero pivot column
    jmp     .Lskip_zero
.Lpivot_nonzero:
    # swap rows k and p if different
    cmpq    %rbx, %r9
    je      .Lno_swap
    # swap full rows: for j=0..n-1
    xorl    %r10d, %r10d       # j = 0
.Lswap_loop:
    # A[k*n + j] <-> A[p*n + j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    leaq    (%r13,%rax,8), %rcx
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rcx), %xmm3
    movsd   (%rdx), %xmm4
    movsd   %xmm4, (%rcx)
    movsd   %xmm3, (%rdx)
    incq    %r10
    cmpq    %r12, %r10
    jl      .Lswap_loop
.Lno_swap:

    # Now compute multipliers for rows below k
    # diagonal = A[k*n + k]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm5   # diag

    # for i = k+1 .. n-1
    leaq    1(%rbx), %rcx   # i = k+1
.Leliminate_rows:
    cmpq    %r12, %rcx
    jge     .Lskip_zero
    # compute A[i*n + k] / diag
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, (%rdx)   # store multiplier into A[i*n + k]

    # for j = k+1 .. n-1: A[i,j] -= mult * A[k,j]
    leaq    1(%rbx), %r10   # j = k+1
.Lupdate_cols:
    cmpq    %r12, %r10
    jge     .Lnext_row
    # A[k*n + j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    leaq    (%r13,%rax,8), %r11
    movsd   (%r11), %xmm7   # A[k,j]
    mulsd   %xmm6, %xmm7    # mult * A[k,j]
    # A[i*n + j]
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    leaq    (%r13,%rax,8), %r11
    movsd   (%r11), %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, (%r11)
    incq    %r10
    jmp     .Lupdate_cols
.Lnext_row:
    incq    %rcx
    jmp     .Leliminate_rows
.Lskip_zero:
    incq    %rbx
    jmp     .Lloop_k

.Ldone:
    movq    %r15, %rax      # return value
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lzero:
    .double 0.0
.Labsmask:
    .quad 0x7fffffffffffffff
    .size lu, .-lu
