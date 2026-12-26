    .text
    .globl lu
    .type lu, @function

// ------------------------------------------------------------
// lu: long lu(long n, double *A, long *ipiv)
//     n  -> %rdi
//     A  -> %rsi
//     ipiv -> %rdx
// Returns 0 if no zero pivot, else (k+1) for first zero pivot column.
// ------------------------------------------------------------

lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r13          // n
    movq    %rsi, %r14          // A
    movq    %rdx, %r15          // ipiv

    xorl    %r12d, %r12d        // r12 = k (column index)
    xorl    %ebx, %ebx          // ebx = return value (0)

.Lloop_k:
    cmpq    %r13, %r12          // if (k >= n) break
    jge     .Ldone

    // ---- Find pivot: max |A[k*n + i][k]| for i in [k, n-1] ----
    movq    %r12, %rax
    imulq   %r13, %rax          // rax = k * n
    addq    %r12, %rax          // rax = k*n + k
    leaq    (%r14,%rax,8), %r8  // r8 = &A[k][k]

    movsd   (%r8), %xmm0        // candidate = A[k][k]
    andpd   .Labsmask(%rip), %xmm0
    movq    %r12, %r9           // best row = k
    movq    %r12, %rcx          // i = k

.Lfind_pivot:
    incq    %rcx                // i++
    cmpq    %r13, %rcx
    jge     .Lpivot_found

    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (%r14,%rax,8), %r10
    movsd   (%r10), %xmm1       // A[i][k]
    andpd   .Labsmask(%rip), %xmm1

    comisd  %xmm0, %xmm1
    jbe     .Lfind_pivot       // if <= skip

    movapd  %xmm1, %xmm0
    movq    %rcx, %r9           // best row = i

    jmp     .Lfind_pivot

.Lpivot_found:
    // store ipiv[k] = p
    movq    %r9, (%r15,%r12,8)

    // ---- Check zero pivot (|A[p][k]| == 0) ----
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (%r14,%rax,8), %r10
    movsd   (%r10), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    je      .Lskip_col          // if A[p][k] == 0 --> skip

    // ---- Swap rows k and p (full length) ----
    cmpq    %r12, %r9
    je      .Lno_swap

    movq    %r12, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r10 // row k start

    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r11 // row p start

    xorl    %eax, %eax          // j = 0
.Lswap_loop:
    cmpq    %r13, %rax
    jge     .Lno_swap

    movsd   (%r10,%rax,8), %xmm0
    movsd   (%r11,%rax,8), %xmm1
    movsd   %xmm1, (%r10,%rax,8)
    movsd   %xmm0, (%r11,%rax,8)

    incq    %rax
    jmp     .Lswap_loop

.Lno_swap:
    // ---- Now perform elimination for column k ----
    // compute pivot = A[k][k]
    movq    %r12, %rax
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (%r14,%rax,8), %r10
    movsd   (%r10), %xmm0       // pivot

    // loop i = k+1 .. n-1
    movq    %r12, %rcx
    incq    %rcx                // i = k+1

.Lrow_loop:
    cmpq    %r13, %rcx
    jge     .Lnext_col

    // factor = A[i][k] / pivot
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (%r14,%rax,8), %r10
    movsd   (%r10), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)        // store L[i][k]

    // now update row i columns k+1..n-1: A[i][j] -= factor * A[k][j]
    movq    %r12, %rax
    incq    %rax                 // j = k+1

.Linner_loop:
    cmpq    %r13, %rax
    jge     .Lrow_done

    // A[i][j]
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    leaq    (%r14,%rdx,8), %r11
    movsd   (%r11), %xmm2        // A[i][j]

    // A[k][j]
    movq    %r12, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    leaq    (%r14,%rdx,8), %r8
    movsd   (%r8), %xmm3         // A[k][j]

    // factor * A[k][j]
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11)        // new A[i][j]

    incq    %rax
    jmp     .Linner_loop

.Lrow_done:
    incq    %rcx
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r12
    jmp     .Lloop_k

.Lskip_col:
    // zero pivot: set return value = k+1, but continue processing
    leaq    1(%r12), %rbx       // rbx = k+1
    incq    %r12
    jmp     .Lloop_k

.Ldone:
    movq    %rbx, %rax          // return value
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
