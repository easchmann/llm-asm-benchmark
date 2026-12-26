    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    sub  $8, %rsp

    mov  %rdi, %r12      /* r12 = m */
    mov  %rsi, %r13      /* r13 = n */
    mov  %rdx, %r14      /* r14 = A */
    mov  %rcx, %r15      /* r15 = x */
    mov  %r8,  %rbx      /* rbx = y */
    mov  %r9,  %r10      /* r10 = tmp */

    /* === Phase 1: Zero y[0..n-1] === */
    xorps %xmm0, %xmm0
    xor   %rcx, %rcx         /* rcx = current index */
    mov   %r13, %rax         /* rax = remaining count */
.Lzero_loop:
    test  %rax, %rax
    jz    .Lphase2
    cmp   $2, %rax
    jl    .Lzero_tail
    movups %xmm0, (%rbx, %rcx, 8)
    add   $2, %rcx
    sub   $2, %rax
    jmp   .Lzero_loop
.Lzero_tail:
    movsd  %xmm0, (%rbx, %rcx, 8)

    /* === Phase 2: Outer loop over rows i = 0..m-1 === */
    xor   %rax, %rax         /* rax = i */
.Louter_loop:
    cmp   %r12, %rax
    jge   .Ldone

    /* rcx = &A[i*n] */
    imul  %r13, %rax, %rcx
    lea   (%r14, %rcx, 8), %rcx

    /* --- Dot product: dot = sum_{j} A[i*n+j] * x[j] --- */
    xorps %xmm0, %xmm0
    xor   %rdx, %rdx         /* rdx = j */
    mov   %r13, %r11         /* r11 = remaining */
.Ldot_loop:
    test  %r11, %r11
    jz    .Ldot_reduce
    cmp   $2, %r11
    jl    .Ldot_tail
    movupd %xmm1, (%rcx, %rdx, 8)
    movupd %xmm2, (%r15, %rdx, 8)
    mulpd  %xmm1, %xmm2
    addpd  %xmm2, %xmm0
    add    $2, %rdx
    sub    $2, %r11
    jmp    .Ldot_loop
.Ldot_tail:
    movsd  (%rcx, %rdx, 8), %xmm1
    mulsd  (%r15, %rdx, 8), %xmm1
    addsd  %xmm1, %xmm0
.Ldot_reduce:
    unpckhpd %xmm0, %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%r10, %rax, 8)   /* store tmp[i] */

    /* --- Update: y[j] += A[i*n+j] * tmp[i] --- */
    movsd  (%r10, %rax, 8), %xmm4
    shufpd $0, %xmm4, %xmm4         /* broadcast tmp[i] to both lanes */
    xor    %rdx, %rdx               /* rdx = j */
    mov    %r13, %r11               /* r11 = remaining */
.Lupd_loop:
    test   %r11, %r11
    jz     .Louter_next
    cmp    $2, %r11
    jl     .Lupd_tail
    movupd %xmm1, (%rcx, %rdx, 8)
    mulpd  %xmm4, %xmm1
    movupd %xmm2, (%rbx, %rdx, 8)
    addpd  %xmm1, %xmm2
    movupd %xmm2, (%rbx, %rdx, 8)
    add    $2, %rdx
    sub    $2, %r11
    jmp    .Lupd_loop
.Lupd_tail:
    movsd  (%rcx, %rdx, 8), %xmm1
    mulsd  %xmm4, %xmm1
    addsd  (%rbx, %rdx, 8), %xmm1
    movsd  %xmm1, (%rbx, %rdx, 8)

.Louter_next:
    inc    %rax
    jmp    .Louter_loop

.Ldone:
    add  $8, %rsp
    pop  %r10
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size atax, .-atax
