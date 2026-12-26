// long cholesky(long n, double *A)
// rdi = n, rsi = A (row-major n x n, element (i,j) at A[i*n + j])
// Cholesky factorization in place; returns 0 on success, j+1 (1-based
// column index) if a pivot is not positive.

    .text
    .globl cholesky
    .p2align 4

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rbx              // rbx = n
    mov     %rsi, %r12              // r12 = A
    xor     %r13d, %r13d            // j = 0

.Ljloop:
    // r9 = &A[j*n]  (base pointer of row j)
    mov     %r13, %rax
    imul    %rbx, %rax              // rax = j*n
    lea     (%r12,%rax,8), %r9

    // d = A[j*n + j]
    movsd   (%r9,%r13,8), %xmm0     // xmm0 = d

    // for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k];
    xor     %ecx, %ecx              // k = 0
.Ldot1:
    cmp     %r13, %rcx
    jae     .Ldot1_done
    movsd   (%r9,%rcx,8), %xmm1     // A[j*n+k]
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Ldot1
.Ldot1_done:

    // if (!(d > 0.0)) return j + 1;
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0            // compare d against 0.0
    jbe     .Lfail                  // d <= 0 or NaN -> fail

    // d = sqrt(d); A[j*n+j] = d;
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r13,8)
    movaps  %xmm0, %xmm15           // keep d in xmm15 across the i-loop

    // for (i = j + 1; i < n; i++)
    lea     1(%r13), %r14           // i = j + 1
    cmp     %rbx, %r14
    jae     .Ljnext
.Liloop:
    // r10 = &A[i*n]
    mov     %r14, %rax
    imul    %rbx, %rax              // rax = i*n
    lea     (%r12,%rax,8), %r10

    // s = A[i*n + j]
    movsd   (%r10,%r13,8), %xmm1    // xmm1 = s

    // for (k = 0; k < j; k++)
    //     s -= A[i*n+k] * A[j*n+k];
    xor     %ecx, %ecx              // k = 0
.Ldot2:
    cmp     %r13, %rcx
    jae     .Ldot2_done
    movsd   (%r10,%rcx,8), %xmm2    // A[i*n+k]
    movsd   (%r9,%rcx,8), %xmm3     // A[j*n+k]
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    inc     %rcx
    jmp     .Ldot2
.Ldot2_done:

    // A[i*n + j] = s / d;
    divsd   %xmm15, %xmm1
    movsd   %xmm1, (%r10,%r13,8)

    inc     %r14
    cmp     %rbx, %r14
    jb      .Liloop

.Ljnext:
    inc     %r13
    cmp     %rbx, %r13
    jb      .Ljloop

    xor     %eax, %eax              // return 0
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.Lfail:
    lea     1(%r13), %rax           // return j + 1
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .type   cholesky, @function
    .size   cholesky, . - cholesky
