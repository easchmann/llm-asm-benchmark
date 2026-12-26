    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
.Lconst_025:
    .double 0.25
.Lconst_0125:
    .double 0.125

    .text
.macro UPDATE_BLOCK
    // r14 = source, r15 = dest
    // i loop
    movq $1, %r10
.Lupdate_i_\@:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r10
    jge .Lupdate_end_i_\@

    // j loop
    movq $1, %r11
.Lupdate_j_\@:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r11
    jge .Lupdate_end_j_\@

    // offset = i*n2 + j*n
    movq %r10, %rax
    imulq %rbx, %rax
    movq %r11, %rcx
    imulq %r13, %rcx
    addq %rcx, %rax

    // src_p = r14 + offset*8
    leaq (%r14,%rax,8), %rdi
    // dst_p = r15 + offset*8
    leaq (%r15,%rax,8), %rsi

    // k loop
    movq $1, %r8
.Lupdate_k_\@:
    movq %r13, %rcx
    subq $2, %rcx
    cmpq %rcx, %r8
    jg .Lupdate_end_k_\@

    // load current and neighbors
    movsd (%rdi), %xmm0          // cur
    movsd -8(%rdi), %xmm1        // left
    movsd 8(%rdi), %xmm2         // right

    // up: src_p - i_stride (rbp)
    movq %rdi, %rax
    subq %rbp, %rax
    movsd (%rax), %xmm3

    // down: src_p + i_stride
    movq %rdi, %rax
    addq %rbp, %rax
    movsd (%rax), %xmm4

    // compute n*8 in rcx
    movq %r13, %rcx
    shlq $3, %rcx

    // back: src_p - n*8
    movq %rdi, %rax
    subq %rcx, %rax
    movsd (%rax), %xmm5

    // front: src_p + n*8
    movq %rdi, %rax
    addq %rcx, %rax
    movsd (%rax), %xmm6

    // sum neighbors
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    // result = cur*0.25 + sum*0.125
    mulsd .Lconst_025(%rip), %xmm0
    mulsd .Lconst_0125(%rip), %xmm7
    addsd %xmm7, %xmm0

    movsd %xmm0, (%rsi)

    // k increment
    incq %r8
    addq $8, %rdi
    addq $8, %rsi
    jmp .Lupdate_k_\@
.Lupdate_end_k_\@:

    // j increment
    incq %r11
    jmp .Lupdate_j_\@
.Lupdate_end_j_\@:

    // i increment
    incq %r10
    jmp .Lupdate_i_\@
.Lupdate_end_i_\@:
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # n2 = n*n
    movq %r13, %rbx
    imulq %r13, %rbx
    # i_stride = n2*8
    movq %rbx, %rbp
    shlq $3, %rbp

    # tsteps loop
.Ltloop:
    # first update: source=A (r14), dest=B (r15)
    UPDATE_BLOCK

    # swap for second update
    xchgq %r14, %r15

    # second update: source=B, dest=A
    UPDATE_BLOCK

    # swap back
    xchgq %r14, %r15

    decq %r12
    jnz .Ltloop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size heat3d, .-heat3d
