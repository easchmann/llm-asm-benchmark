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
    movq    $0, %rax            // return value (zero if no zero pivot)

.Louter_loop:
    cmpq    %r14, %r12
    jge     .Ldone

    // Find pivot in column k, rows k..n-1
    imulq   %r14, %r12          // r12 = k*n (but we need k*temp)
    movq    %r12, %rbx          // rbx = k*n
    movq    %r12, %rcx
    addq    %r12, %rcx          // rcx = k (original) * n + k? Actually we'll fix below

    // Let's recompute properly: r12 = k, use separate registers
    movq    %r12, %rcx          // save k into rcx for later
    imulq   %r14, %rcx          // rcx = k * n
    movq    %rcx, %rbx          // base address offset for row k

    // now find max abs in column k, rows k..n-1
    movq    %rcx, %rax          // rax = k*n + k  (element A[k,k] offset)
    addq    %rcx, %rax          // wrong, we'll do step by step

    // Actually: column offset = k, row offset = i*n
    // We'll use: for i from k to n-1, compare fabs(A[i*n + k])
    movq    %r12, %rdi          // i = k
    movq    %rdi, %rsi
    imulq   %r14, %rsi          // i*n
    addq    %r12, %rsi          // + k  => offset
    leaq    (%r15,%rsi,8), %rsi // address of A[i,k]
    movsd   (%rsi), %xmm0       // candidate
    andpd   .Labsmask(%rip), %xmm0 // fabs
    movq    %rdi, %r8           // pivot row = i

    movq    %r12, %rsi          // i = k
    incq    %rsi                // start from k+1
.Lpivot_loop:
    cmpq    %r14, %rsi
    jge     .Lpivot_done

    imulq   %r14, %rdx          // careful, rdx currently used? No, we'll use a temp
    // Actually use a temp register: let's use r9
    movq    %rsi, %r9
    imulq   %r14, %r9
    addq    %r12, %r9
    leaq    (%r15,%r9,8), %r9
    movsd   (%r9), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_next        // if abs(candidate) >= abs(current), skip

    movsd   %xmm1, %xmm0
    movq    %rsi, %r8           // pivot row = i

.Lpivot_next:
    incq    %rsi
    jmp     .Lpivot_loop

.Lpivot_done:
    // r8 = pivot row
    movq    %r8, %rax
    cmpq    %r12, %r8
    je      .Lno_swap

    // swap rows r12 and r8
    movq    %r12, %rsi
    imulq   %r14, %rsi          // row k offset
    leaq    (%r15,%rsi,8), %rsi // A + (k*n + 0)
    movq    %r8, %rdi
    imulq   %r14, %rdi
    leaq    (%r15,%rdi,8), %rdi // A + (p*n + 0)

    xorl    %ecx, %ecx
.Lswap_loop:
    cmpq    %r14, %rcx
    jge     .Lswap_done
    movsd   (%rsi,%rcx,8), %xmm0
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lswap_loop
.Lswap_done:

.Lno_swap:
    // store ipiv[k] = pivot row
    movq    %r8, (%r13,%r12,8)

    // Check if pivot is zero
    movq    %r12, %rsi
    imulq   %r14, %rsi
    addq    %r12, %rsi
    leaq    (%r15,%rsi,8), %rsi
    movsd   (%rsi), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero_pivot        // if equals 0

    // Divide column below diagonal
    movq    %r12, %rsi
    imulq   %r14, %rsi
    addq    %r12, %rsi
    leaq    (%r15,%rsi,8), %rsi  // address of A[k,k]
    movsd   (%rsi), %xmm0        // pivot
    movsd   %xmm0, -8(%rsp)      // store pivot on stack for later? not needed, just use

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
    divsd   %xmm0, %xmm1        // A[i,k] /= pivot
    movsd   %xmm1, (%r9)
    incq    %rdi
    jmp     .Ldiv_loop
.Ldiv_done:

    // Update trailing submatrix: for i = k+1..n-1, for j = k+1..n-1
    movq    %r12, %rdi
    incq    %rdi                // i = k+1
.Lrow_loop:
    cmpq    %r14, %rdi
    jge     .Lrow_done
    movq    %rdi, %r9
    imulq   %r14, %r9
    addq    %r12, %r9
    leaq    (%r15,%r9,8), %r9   // A[i, k] (the quotient)
    movsd   (%r9), %xmm2        // L_ik

    movq    %rdi, %r10
    imulq   %r14, %r10
    leaq    (%r15,%r10,8), %r10 // A[i,0] base
    movq    %r12, %r11
    imulq   %r14, %r11
    leaq    (%r15,%r11,8), %r11 // A[k,0] base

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
    // if zero pivot, no division/update, set return value = k
    movq    %r12, %rax          // return k
    jmp     .Ldone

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

    .size lu, .-lu
