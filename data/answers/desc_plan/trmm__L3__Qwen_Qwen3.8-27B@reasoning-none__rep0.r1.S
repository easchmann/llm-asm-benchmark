.text
.globl trmm
.type trmm, @function

trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9

    movq  %rdi, %r13
    movq  %rsi, %r14
    movq  %rdx, %r8
    movq  %rcx, %r9

    movsd %xmm0, %xmm15
    punpcklqdq %xmm15, %xmm15
    punpcklqdq %xmm15, %ymm15

    movq  %r13, %rax
    shlq  $3, %rax
    movq  %rax, %rbp

    movq  %r14, %rax
    shlq  $3, %rax
    movq  %rax, %rbx

    movq  %r14, %rax
    shrq  $3, %rax
    movq  %rax, %r12

    movq  %r14, %rax
    andq  $7, %rax
    movq  %rax, %r15

    xorq  %rax, %rax

.outer:
    cmpq  %r13, %rax
    jge   .done

    movq  %rax, %rcx
    imulq %rbx, %rcx
    addq  %r9, %rcx

    movq  %rax, %rdx
    addq  $1, %rdx
    imulq %rbp, %rdx
    movq  %rax, %r11
    shlq  $3, %r11
    addq  %r11, %rdx
    addq  %r8, %rdx

    movq  %rax, %rdi
    addq  $1, %rdi

    .k_loop:
    cmpq  %r13, %rdi
    jge   .scale_row

    movsd (%rdx), %xmm0
    punpcklqdq %xmm0, %xmm0
    punpcklqdq %xmm0, %ymm1

    movq  %rdi, %r11
    imulq %rbx, %r11
    addq  %r9, %r11

    xorq  %r10, %r10

    .vec_loop:
    cmpq  %r12, %r10
    jge   .tail

    leaq  (%rcx, %r10, 64), %r11
    leaq  (%r11, %r10, 64), %r10
    # This is wrong. Let me fix address calculation.

    # I need: B_i + j*64 and B_k + j*64
    # j is in r10 (count of chunks processed so far)
    # offset = r10 * 64

    movq  %r10, %rax
    shlq  $6, %rax

    movupd (%rcx, %rax), %ymm0
    movupd (%r11, %rax), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    movupd %ymm0, (%rcx, %rax)

    addq  $1, %r10
    cmpq  %r12, %r10
    jl    .vec_loop

    .tail:
    cmpq  $0, %r15
    je    .adv_k

    movq  %r12, %rax
    shlq  $6, %rax
    addq  %rcx, %rax

    movq  %r12, %rcx
    shlq  $6, %rcx
    addq  %r11, %rcx

    movq  %r15, %rdi

    .tail_loop:
    cmpq  $0, %rdi
    je    .adv_k

    movsd (%rax), %xmm0
    movsd (%rcx), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, (%rax), (%rax)
    addq  $8, %rax
    addq  $8, %rcx
    decq  %rdi
    jg    .tail_loop

    .adv_k:
    addq  %rbp, %rdx
    incq  %rdi
    jmp   .k_loop

    .scale_row:
    xorq  %rax, %rax

    .scale_vec:
    cmpq  %r12, %rax
    jge   .scale_tail

    movq  %rax, %rcx
    shlq  $6, %rcx
    movupd (%rcx, %rcx, 8), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    movupd %ymm0, (%rcx, %rcx, 8)
    incq  %rax
    jmp   .scale_vec

    .scale_tail:
    cmpq  $0, %r15
    je    .next_i

    movq  %r12, %rax
    shlq  $6, %rax
    addq  %r9, %rax

    movq  %r15, %rdi

    .scale_t:
    cmpq  $0, %rdi
    je    .next_i

    vmulsd %xmm15, (%rax), (%rax)
    addq  $8, %rax
    decq  %rdi
    jg    .scale_t

    .next_i:
    incq  %rax
    jmp   .outer

    .done:
    popq  %r9
    popq  %r8
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
