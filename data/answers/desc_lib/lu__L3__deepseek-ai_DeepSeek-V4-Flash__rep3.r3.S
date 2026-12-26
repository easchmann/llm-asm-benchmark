    .text
    .globl lu
    .type lu, @function

// long lu(long n, double *A, long *ipiv)
// rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12          // n
    movq    %rsi, %r13          // A
    movq    %rdx, %r14          // ipiv

    xorl    %r15d, %r15d        // return value: 0 initially

    testq   %r12, %r12
    jz      .Ldone               // n == 0 -> return 0

    // Loop over columns k = 0 .. n-1
    xorl    %ebx, %ebx          // k = 0
.Lloop_k:
    cmpq    %r12, %rbx
    jge     .Ldone

    // Find pivot: abs max in column k from rows k..n-1
    // We scan column k of A: element (i,k) = A[i*n + k]
    movq    %r12, %rax
    imulq   %rbx, %rax          // k * n
    addq    %rbx, %rax          // offset = k*n + k
    leaq    (%r13,%rax,8), %r8  // pointer to A[k*n + k]
    movsd   (%r8), %xmm0        // candidate = A[k][k]
    // Absolute value
    movapd  %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1
    movsd   %xmm1, %xmm2        // max_abs

    movq    %rbx, %rcx          // pivot_row = k
    leaq    1(%rbx), %rax       // i = k+1
    cmpq    %r12, %rax
    jge     .Lpivot_done

    // Loop over i > k
.Lfind_pivot:
    // pointer to A[i*n + k]
    movq    %r12, %rdx
    imulq   %rax, %rdx
    addq    %rbx, %rdx
    leaq    (%r13,%rdx,8), %rdx
    movsd   (%rdx), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    comisd  %xmm2, %xmm0
    jbe     .Lno_update
    // update pivot
    movsd   %xmm0, %xmm2
    movq    %rax, %rcx          // pivot_row = i
.Lno_update:
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lfind_pivot

.Lpivot_done:
    // store ipiv[k] = pivot_row
    movq    %rcx, (%r14,%rbx,8)

    // if pivot_row != k, swap rows k and pivot_row
    cmpq    %rbx, %rcx
    je      .Lno_swap

    // swap rows: A[k * n + j] <-> A[p * n + j]  for j=0..n-1
    movq    %r12, %rax
    imulq   %rbx, %rax          // k*n
    movq    %r12, %rdx
    imulq   %rcx, %rdx          // p*n
    leaq    (%r13,%rax,8), %r8
    leaq    (%r13,%rdx,8), %r9
    xorl    %r10d, %r10d        // j = 0
.Lswap_row:
    cmpq    %r12, %r10
    jge     .Lno_swap
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    movsd   %xmm1, (%r8)
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    incq    %r10
    jmp     .Lswap_row

.Lno_swap:
    // Check pivot value (A[k][k] after possible swap)
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %r8
    movsd   (%r8), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero_pivot          // exact zero -> skip elimination

    // Multiply inverse of pivot for below rows
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1          // invpiv = 1/A[k][k]

    // For i = k+1 .. n-1:
    //   factor = A[i][k] * invpiv
    //   A[i][k] = factor   (store in lower part)
    //   For j = k+1 .. n-1: A[i][j] -= factor * A[k][j]

    leaq    1(%rbx), %rax         // i = k+1
    cmpq    %r12, %rax
    jge     .Lno_elim

.Lelim_i:
    // compute offset (i*n + k)
    movq    %r12, %rdx
    imulq   %rax, %rdx
    addq    %rbx, %rdx
    leaq    (%r13,%rdx,8), %r8    // &A[i][k]
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2          // factor
    movsd   %xmm2, (%r8)          // store in A[i][k]

    // row pointers
    movq    %r12, %rdx
    imulq   %rax, %rdx
    addq    %rbx, %rdx
    leaq    (%r13,%rdx,8), %r8    // &A[i][k]
    // pointer to row k
    movq    %r12, %rdx
    imulq   %rbx, %rdx
    leaq    (%r13,%rdx,8), %r9    // &A[k][0]

    // now j = k+1 .. n-1
    leaq    1(%rbx), %r10         // j
.Lelim_j:
    cmpq    %r12, %r10
    jge     .Lnext_i
    // load A[i][j], A[k][j]
    movq    %r12, %rdx
    imulq   %rax, %rdx
    addq    %r10, %rdx
    leaq    (%r13,%rdx,8), %rdx
    movsd   (%rdx), %xmm0
    movq    %r12, %rdx
    imulq   %rbx, %rdx
    addq    %r10, %rdx
    leaq    (%r13,%rdx,8), %rdx
    movsd   (%rdx), %xmm3
    mulsd   %xmm2, %xmm3         // factor * A[k][j]
    subsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdx)

    incq    %r10
    jmp     .Lelim_j

.Lnext_i:
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lelim_i

.Lno_elim:
    jmp     .Lnext_k

.Lzero_pivot:
    // pivot == 0: store k+1 as return val (first zero pivot)
    testq   %r15, %r15
    jnz     .Lkeep_ret
    leaq    1(%rbx), %r15         // return k+1
.Lkeep_ret:

.Lnext_k:
    incq    %rbx
    jmp     .Lloop_k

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
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0
.Lone:
    .double 1.0

.Lend:
    .size lu, .Lend - lu
