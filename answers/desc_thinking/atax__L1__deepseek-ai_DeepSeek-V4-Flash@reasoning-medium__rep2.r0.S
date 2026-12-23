/* atax: compute y = A^T * (A * x) for an m x n matrix A (row-major),
   and vectors x (length n), y (length n), tmp (length m).

   Parameters:
     rdi = m
     rsi = n
     rdx = A
     rcx = x
     r8  = y
     r9  = tmp (scratch, unused)
*/

    .text
    .globl atax
    .type atax, @function

atax:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to callee-saved registers */
    mov     %rdi, %r12      /* m */
    mov     %rsi, %r13      /* n */
    mov     %rdx, %r14      /* A */
    mov     %rcx, %r15      /* x */
    mov     %r8,  %rbp      /* y */

    /* Zero out y[0..n-1] */
    vpxor   %ymm0, %ymm0, %ymm0          /* all zeros */
    mov     %r13, %rcx                   /* n */
    test    %rcx, %rcx
    jz      .y_zero_done

    /* vector zero: while n >= 4 */
    mov     %rcx, %rdx
    shr     $2, %rdx
    je      .y_zero_scalar
    mov     %rbp, %rax                   /* y pointer */
.Ly_zero_vec:
    vmovupd (%rax), %ymm0
    add     $32, %rax
    dec     %rdx
    jne     .Ly_zero_vec

    /* scalar zero remainder */
.y_zero_scalar:
    mov     %rcx, %rdx
    and     $3, %edx
    test    %rdx, %rdx
    jz      .y_zero_done
    vmovsd  %xmm0, %xmm0, %xmm0          /* low 64 bits zero */
Ly_zero_scalar:
    movsd   %xmm0, (%rax)
    add     $8, %rax
    dec     %rdx
    jne     Ly_zero_scalar
.y_zero_done:

    /* Main loop over rows i = 0..m-1 */
    xor     %ebx, %ebx                   /* i = 0 */
    cmp     %r12, %rbx
    jge     .end

.row_loop:
    /* Compute tmp_i = sum_j A[i][j] * x[j] */
    /* r9  = A + i*n*8 */
    mov     %r14, %r9
    mov     %rbx, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %rax, %r9

    /* r10 = x */
    mov     %r15, %r10

    /* r11 = n */
    mov     %r13, %r11

    /* vector dot product (4 doubles at a time) */
    vpxor   %ymm1, %ymm1, %ymm1          /* accumulator zero */
    mov     %r11, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    jz      .dot_scalar

.dot_vec:
    vmovupd (%r9), %ymm2
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm1, %ymm5, %ymm1
    add     $32, %r9
    add     $32, %r10
    dec     %rcx
    jne     .dot_vec

    /* horizontal add: ymm1 -> xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0

    /* scalar remainder for dot */
.dot_scalar:
    mov     %r11, %rcx
    and     $3, %ecx
    test    %rcx, %rcx
    jz      .dot_done
.dot_scalar_loop:
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %r9
    add     $8, %r10
    dec     %rcx
    jne     .dot_scalar_loop
.dot_done:
    /* xmm0 = tmp_i */

    /* Broadcast tmp_i to all lanes of ymm4 */
    vbroadcastsd %xmm0, %ymm4

    /* Update y[j] += A[i][j] * tmp_i */
    /* Reset r9 to A[i][0] */
    mov     %r14, %r9
    mov     %rbx, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %rax, %r9

    /* r10 = y */
    mov     %rbp, %r10
    /* r11 = n */
    mov     %r13, %r11

    /* vector update (4 doubles at a time) */
    mov     %r11, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    jz      .update_scalar

.update_vec:
    vmovupd (%r9), %ymm2        /* A[i][j] */
    vmulpd  %ymm4, %ymm2, %ymm3 /* * tmp_i */
    vmovupd (%r10), %ymm5       /* y[j] */
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r10)
    add     $32, %r9
    add     $32, %r10
    dec     %rcx
    jne     .update_vec

.update_scalar:
    mov     %r11, %rcx
    and     $3, %ecx
    test    %rcx, %rcx
    jz      .update_done
.update_scalar_loop:
    movsd   (%r9), %xmm2
    mulsd   %xmm0, %xmm2        /* * tmp_i */
    movsd   (%r10), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %rcx
    jne     .update_scalar_loop
.update_done:

    /* Next row */
    inc     %rbx
    cmp     %r12, %rbx
    jl      .row_loop

.end:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size atax, .-atax
