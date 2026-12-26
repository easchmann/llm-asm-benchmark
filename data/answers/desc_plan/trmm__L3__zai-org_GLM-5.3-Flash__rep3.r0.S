/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B := alpha * A^T * B, where A is m x m unit lower triangular (row-major)
 * and B is m x n (row-major). In-place, no temporaries, no calls.
 *
 * Strategy (see plan):
 *   result(i,j) = alpha * ( B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j) )
 * For i ascending: first scale row i of B by alpha, then for each k > i
 * add A(k,i) * row_k of B into row i. When iteration i starts, rows
 * 0..i-1 hold final values and rows i..m-1 hold original values (each
 * prior iteration only wrote its own row and read only rows below it),
 * so the in-place accumulation is safe.
 *
 * System V AMD64 args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
 */

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    /* Save callee-saved integer registers. */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov  rbx, rdi                 /* rbx = m                      */
    mov  rbp, rsi                 /* rbp = n                      */
    mov  r12, rdx                 /* r12 = A                      */
    mov  r13, rcx                 /* r13 = B                      */

    vbroadcastsd ymm0, xmm0       /* ymm0 = alpha in all lanes    */

    mov  r9, rbp
    shl  r9, 3                    /* r9  = n*8  : B row stride    */
    mov  r11, rbx
    shl  r11, 3                   /* r11 = m*8  : A column stride */

    xor  r14, r14                 /* r14 = i                      */
    mov  r15, r13                 /* r15 = B + i*n*8 (start of row i) */

.Louter:
    /*
     * r8 = first strictly-lower element of column i of A = A(i+1, i),
     * byte offset ((i+1)*m + i)*8 from A:
     *   rax = (i+1) * m*8 ; r8 = A + rax + i*8
     */
    lea  rax, [r14 + 1]
    imul rax, r11
    lea  r8, [r12 + rax]
    lea  r8, [r8 + r14*8]

    /* ---------- step (a): scale row i of B by alpha ---------- */
    xor  r10, r10                 /* r10 = byte offset within row */
.Lscale64:
    lea  rdi, [r10 + 64]
    cmp  rdi, r9
    ja   .Lscale32
    vmulpd ymm1, ymm0, [r15 + r10]
    vmulpd ymm2, ymm0, [r15 + r10 + 32]
    vmovupd [r15 + r10], ymm1
    vmovupd [r15 + r10 + 32], ymm2
    mov  r10, rdi
    jmp  .Lscale64
.Lscale32:
    lea  rdi, [r10 + 32]
    cmp  rdi, r9
    ja   .LscaleTail
    vmulpd ymm1, ymm0, [r15 + r10]
    vmovupd [r15 + r10], ymm1
    mov  r10, rdi
    jmp  .Lscale32
.LscaleTail:
    cmp  r10, r9
    jae  .LscaleDone
    movsd xmm1, [r15 + r10]
    mulsd xmm1, xmm0
    movsd [r15 + r10], xmm1
    add  r10, 8
    jmp  .LscaleTail
.LscaleDone:

    /* ---------- step (b): accumulate A(k,i) * row_k, k = i+1..m-1 ---------- */
    mov  rcx, rbx
    sub  rcx, r14
    dec  rcx                      /* rcx = m - i - 1 (number of k iterations) */
    jz   .LnextI                  /* covers i == m-1 and m == 1           */

    lea  rax, [r15 + r9]          /* rax = src row pointer (row i+1 first) */
.Lkloop:
    movsd xmm6, [r8]              /* scalar A(k,i) for the tail loop      */
    vbroadcastsd ymm5, [r8]       /* ymm5 = A(k,i) broadcast              */

    xor  r10, r10
.Laxpy64:
    lea  rdx, [r10 + 64]
    cmp  rdx, r9
    ja   .Laxpy32
    vmulpd ymm3, ymm5, [rax + r10]
    vmulpd ymm4, ymm5, [rax + r10 + 32]
    vaddpd ymm1, ymm3, [r15 + r10]
    vaddpd ymm2, ymm4, [r15 + r10 + 32]
    vmovupd [r15 + r10], ymm1
    vmovupd [r15 + r10 + 32], ymm2
    mov  r10, rdx
    jmp  .Laxpy64
.Laxpy32:
    lea  rdx, [r10 + 32]
    cmp  rdx, r9
    ja   .LaxpyTail
    vmulpd ymm3, ymm5, [rax + r10]
    vaddpd ymm1, ymm3, [r15 + r10]
    vmovupd [r15 + r10], ymm1
    mov  r10, rdx
    jmp  .Laxpy32
.LaxpyTail:
    cmp  r10, r9
    jae  .LaxpyDone
    movsd xmm1, [rax + r10]
    mulsd xmm1, xmm6
    addsd xmm1, [r15 + r10]
    movsd [r15 + r10], xmm1
    add  r10, 8
    jmp  .LaxpyTail
.LaxpyDone:
    add  rax, r9                  /* next B row down                      */
    add  r8, r11                  /* next element down column i of A      */
    dec  rcx
    jnz  .Lkloop

.LnextI:
    add  r15, r9                  /* advance to row i+1 of B              */
    inc  r14
    cmp  r14, rbx
    jl   .Louter

    vzeroupper
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

    .size trmm, .-trmm
