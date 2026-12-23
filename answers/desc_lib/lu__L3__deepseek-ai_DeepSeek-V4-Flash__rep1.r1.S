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

    movq    %rdi, %r14          // n
    movq    %rsi, %r15          // A
    movq    %rdx, %r13          // ipiv

    xorl    %r12d, %r12d        // k = 0
    xorl    %eax, %eax          // return value = 0 (no zero pivot found)

.Louter_loop:
    cmpq    %r14, %r12
    jge     .Ldone

    // Compute base offsets
    movq    %r12, %rbx          // save k
    imulq   %r14, %rbx          // rbx = k*n (row k offset)

    // Find pivot: max |A[i*n + k]| for i = k..n-1
    leaq    (%r15,%rbx,8), %rcx // A[k*n + 0]
    addq    %r12, %rcx          // + k => A[k*n + k]
    movsd   (%rcx), %xmm0       // candidate = A[k,k]
    andpd   .Labsmask(%rip), %xmm0
    movq    %r12, %r8           // pivot row = k

    movq    %r12, %r9
    incq    %r9                 // i = k+1
.Lpivot_loop:
    cmpq    %r14, %r9
    jge     .Lpivot_done

    // offset = i*n + k
    movq    %r9, %r10
    imulq   %r14, %r10
    addq    %r12, %r10
    leaq    (%r15,%r10,8), %r10 // address A[i*n + k]
    movsd   (%r10), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_next        // if abs(candidate) >= abs(current), skip

    movsd   %xmm1, %xmm0
    movq    %r9, %r8            // pivot row = i

.Lpivot_next:
    incq    %r9
    jmp     .Lpivot_loop

.Lpivot_done:
    // Store ipiv[k] = pivot row
    movq    %r8, (%r13,%r12,8)

    // Check if pivot is zero
    movq    %r8, %r10
    imulq   %r14, %r10
    addq    %r12, %r10
    leaq    (%r15,%r10,8), %r10 // address of pivot element
    movsd   (%r10), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero_pivot        // if pivot == 0

    // If pivot row != k, swap rows k and pivot row
    cmpq    %r12, %r8
    je      .Lno_swap

    // swap rows k and r8 (full length n)
    movq    %rbx, %rsi          // row k start offset
    leaq    (%r15,%rsi,8), %rsi // row k address
    movq    %r8, %rdi
    imulq   %r14, %rdi
    leaq    (%r15,%rdi,8), %rdi // pivot row address

    xorl    %ecx, %ecx
.Lswap_loop:
    cmpq    %r14, %rcx
    jge     .Lswap_done
    movsd   (%rsi,%rcx,8), %xmm2
    movsd   (%rdi,%rcx,8), %xmm3
    movsd   %xmm3, (%rsi,%rcx,8)
    movsd   %xmm2, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lswap_loop
.Lswap_done:

.Lno_swap:
    // Divide column below diagonal: A[i,k] /= A[k,k] for i = k+1..n-1
    movq    %rbx, %rsi
    addq    %r12, %rsi
    leaq    (%r15,%rsi,8), %rsi // address of A[k,k]
    movsd   (%rsi), %xmm0       // pivot value

    movq    %r12, %rdi
    incq    %rdi                // i = k+1
.Ldiv_loop:
    cmpq    %r14, %rdi
    jge     .Ldiv_done
    movq    %rdi, %r9
    imulq   %r14, %r9
    addq    %r12, %r9
    leaq    (%r15,%r9,8), %r9   // A[i,k]
    movsd   (%r9), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)
    incq    %rdi
    jmp     .Ldiv_loop
.Ldiv_done:

    // Update trailing submatrix: for i = k+1..n-1
    movq    %r12, %rdi
    incq    %rdi                // i = k+1
.Lrow_loop:
    cmpq    %r14, %rdi
    jge     .Lrow_done

    // L_ik = A[i,k]
    movq    %rdi, %r9
    imulq   %r14, %r9
    addq    %r12, %r9
    leaq    (%r15,%r9,8), %r9
    movsd   (%r9), %xmm2        // L_ik

    // row i base
    movq    %rdi, %r10
    imulq   %r14, %r10
    leaq    (%r15,%r10,8), %r10 // A[i,0]

    // row k base
    movq    %rbx, %r11
    leaq    (%r15,%r11,8), %r11 // A[k,0]

    // for j = k+1 .. n-1
    movq    %r12, %rsi
    incq    %rsi                // j = k+1
.Lcol_loop:
    cmpq    %r14, %rsi
    jge     .Lcol_done
    movsd   (%r10,%rsi,8), %xmm3   // A[i,j]
    movsd   (%r11,%rsi,8), %xmm4   // A[k,j]
    mulsd   %xmm2, %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, (%r10,%rsi,8)
    incq    %rsi
    jmp     .Lcol_loop
.Lcol_done:
    incq    %rdi
    jmp     .Lrow_loop
.Lrow_done:

    jmp     .Lnext_k

.Lzero_pivot:
    // Set return value = k (first zero pivot column)
    movq    %r12, %rax

.Lnext_k:
    incq    %r12
    jmp     .Louter_loop

.Ldone:
    // restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .size lu, lu_end - lu
lu_end:
