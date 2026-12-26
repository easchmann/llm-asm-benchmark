    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    mov  %rdi, %r12      /* r12 = m */
    mov  %rsi, %r13      /* r13 = n */
    mov  %rdx, %r14      /* r14 = A */
    mov  %rcx, %r15      /* r15 = x */
    mov  %r8,  %rbx      /* rbx = y */
    mov  %r9,  %r10      /* r10 = tmp */

    /* === Phase 1: zero y[0..n-1] === */
    xor  %rax, %rax
    mov  %r13, %rcx
    xorps  %xmm0, %xmm0
.Lzero_y:
    cmp  $2, %rcx
    jle  .Lzero_y_tail
    movups %xmm0, (%rbx, %rax, 8)
    add  $2, %rax
    sub  $2, %rcx
    jmp  .Lzero_y
.Lzero_y_tail:
    test %rcx, %rcx
    je   .Louter_start
    movq $0, (%rbx, %rax, 8)
    inc  %rax
    dec  %rcx
    jmp  .Lzero_y_tail

    /* === Phase 2: outer loop over rows i = 0..m-1 === */
.Louter_start:
    xor  %r11, %r11
.Louter:
    cmp  %r12, %r11
    jge  .Ldone

    /* row pointer in rax = A + i*n */
    imul %r13, %r11, %rax
    lea  (%r14, %rax, 8), %rax

    /* --- dot product: dot = sum_j A[i*n+j]*x[j] --- */
    xorps  %xmm0, %xmm0
    xor  %rcx, %rcx
    mov  %r13, %rsi

.Ldot:
    cmp  $2, %rsi
    jle  .Ldot_tail
    movupd %xmm1, (%rax, %rcx, 8)
    movupd %xmm2, (%r15, %rcx, 8)
    mulpd  %xmm1, %xmm2
    addpd  %xmm2, %xmm0
    add  $2, %rcx
    sub  $2, %rsi
    jmp  .Ldot
.Ldot_tail:
    test %rsi, %rsi
    jz   .Ldot_reduce
    movsd  (%rax, %rcx, 8), %xmm1
    mulsd  (%r15, %rcx, 8), %xmm1
    addsd  %xmm1, %xmm0
    inc  %rcx
    dec  %rsi
    jmp  .Ldot_tail
.Ldot_reduce:
    unpckhpd %xmm0, %xmm1
    addsd  %xmm1, %xmm0
    movsd %xmm0, (%r10, %r11, 8)

    /* --- update: y[j] += A[i*n+j] * tmp[i] --- */
    movsd %xmm0, %xmm4
    shufpd $0, %xmm4, %xmm4
    xor  %rcx, %rcx
    mov  %r13, %rsi

.Lupdate:
    cmp  $2, %rsi
    jle  .Lupdate_tail
    movupd %xmm1, (%rax, %rcx, 8)
    movupd %xmm5, (%rbx, %rcx, 8)
    mulpd  %xmm4, %xmm1
    addpd  %xmm1, %xmm5
    movupd %xmm5, (%rbx, %rcx, 8)
    add  $2, %rcx
    sub  $2, %rsi
    jmp  .Lupdate
.Lupdate_tail:
    test %rsi, %rsi
    jz   .Louter_next
    movsd  (%rax, %rcx, 8), %xmm1
    mulsd  %xmm4, %xmm1
    movsd  (%rbx, %rcx, 8), %xmm5
    addsd  %xmm1, %xmm5
    movsd  %xmm5, (%rbx, %rcx, 8)
    inc  %rcx
    dec  %rsi
    jmp  .Lupdate_tail

.Louter_next:
    inc  %r11
    jmp  .Louter

.Ldone:
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size atax, .-atax
