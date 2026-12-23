    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    mov  %rdi, %r12      /* r12 = m */
    mov  %rsi, %r13      /* r13 = n */
    mov  %rdx, %r14      /* r14 = A */
    mov  %rcx, %r15      /* r15 = x */
    mov  %r8,  %rbx      /* rbx = y */
    mov  %r9,  %r10      /* r10 = tmp */

    /* === Phase 1: zero y[0..n-1] === */
    xor  %rax, %rax
    mov  %r13, %rcx
.Lzero_y:
    cmp  $4, %rcx
    jle  .Lzero_y_tail
    vpxor  %ymm0, %ymm0, %ymm0
    vmovups  %ymm0, (%rbx, %rax, 8)
    add  $4, %rax
    sub  $4, %rcx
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

    /* row pointer = &A[i*n] */
    imul %r13, %r11, %rax
    lea  (%r14, %rax, 8), %rax

    /* --- dot product: tmp[i] = sum_j A[i*n+j]*x[j] --- */
    vpxor  %ymm0, %ymm0, %ymm0
    xor  %rcx, %rcx
    mov  %r13, %rsi
    vpxor  %xmm3, %xmm3, %xmm3

.Ldot:
    cmp  $4, %rsi
    jle  .Ldot_tail
    vmovupd %ymm1, (%rax, %rcx, 8)
    vmovupd %ymm2, (%r15, %rcx, 8)
    vmulpd  %ymm1, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add  $4, %rcx
    sub  $4, %rsi
    jmp  .Ldot
.Ldot_tail:
    test %rsi, %rsi
    jz   .Ldot_reduce
    vmulsd (%rax, %rcx, 8), %xmm1, %xmm1
    vmulsd (%r15, %rcx, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc  %rcx
    dec  %rsi
    jmp  .Ldot_tail
.Ldot_reduce:
    vaddsd     %xmm3, %xmm0, %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    vunpckhpd  %xmm0, %xmm0, %xmm1
    vaddsd     %xmm1, %xmm0, %xmm0
    /* xmm0[0] = tmp[i] */
    movsd %xmm0, (%r10, %r11, 8)

    /* --- update: y[j] += A[i*n+j] * tmp[i], j = 0..n-1 --- */
    vbroadcastsd %xmm0, %ymm4
    xor  %rcx, %rcx
    mov  %r13, %rsi

.Lupdate:
    cmp  $4, %rsi
    jle  .Lupdate_tail
    vmovupd %ymm1, (%rax, %rcx, 8)
    vmovupd %ymm5, (%rbx, %rcx, 8)
    vmulpd  %ymm1, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx, %rcx, 8)
    add  $4, %rcx
    sub  $4, %rsi
    jmp  .Lupdate
.Lupdate_tail:
    test %rsi, %rsi
    jz   .Louter_next
    vmulsd (%rax, %rcx, 8), %xmm4, %xmm4
    vaddsd (%rbx, %rcx, 8), %xmm4, %xmm4
    movsd  %xmm4, (%rbx, %rcx, 8)
    inc  %rcx
    dec  %rsi
    jmp  .Lupdate_tail

.Louter_next:
    inc  %r11
    jmp  .Louter

.Ldone:
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size atax, .-atax
