    .macro UPDATE_BLOCK src, dst
        // i loop
        movq $1, %rcx
    .Lup_i_\@:
        cmpq %r8, %rcx
        jg .Lup_i_end_\@
        // j loop
        movq $1, %rdx
    .Lup_j_\@:
        cmpq %r8, %rdx
        jg .Lup_j_end_\@
        // compute offset_base = (i*n + j)*n
        movq %rcx, %r9
        imulq %r13, %r9
        addq %rdx, %r9
        imulq %r13, %r9
        // k loop
        movq $1, %rsi
    .Lup_k_\@:
        cmpq %r8, %rsi
        jg .Lup_k_end_\@
        // index = offset_base + k
        movq %r9, %r10
        addq %rsi, %r10
        // address of src[index]
        leaq (\src,%r10,8), %r11
        // load current value
        movsd (%r11), %xmm0
        // sum = 0
        xorpd %xmm1, %xmm1
        // + n2
        leaq (%r11,%r15,8), %rax
        movsd (%rax), %xmm2
        addsd %xmm2, %xmm1
        // - n2
        movq %r15, %rdi
        negq %rdi
        leaq (%r11,%rdi,8), %rax
        movsd (%rax), %xmm2
        addsd %xmm2, %xmm1
        // + n
        leaq (%r11,%r13,8), %rax
        movsd (%rax), %xmm2
        addsd %xmm2, %xmm1
        // - n
        movq %r13, %rdi
        negq %rdi
        leaq (%r11,%rdi,8), %rax
        movsd (%rax), %xmm2
        addsd %xmm2, %xmm1
        // +1
        movsd 8(%r11), %xmm2
        addsd %xmm2, %xmm1
        // -1
        movsd -8(%r11), %xmm2
        addsd %xmm2, %xmm1
        // result = 0.25 * a + 0.125 * sum
        mulsd %xmm14, %xmm0
        mulsd %xmm15, %xmm1
        addsd %xmm1, %xmm0
        // store to dst[index]
        leaq (\dst,%r10,8), %rax
        movsd %xmm0, (%rax)
        // k++
        incq %rsi
        jmp .Lup_k_\@
    .Lup_k_end_\@:
        // j++
        incq %rdx
        jmp .Lup_j_\@
    .Lup_j_end_\@:
        // i++
        incq %rcx
        jmp .Lup_i_\@
    .Lup_i_end_\@:
    .endm

    .text
    .globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // arguments:
    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r14    // tsteps
    movq %rsi, %r13    // n
    movq %rdx, %rbx    // A
    movq %rcx, %r12    // B

    // n2 = n * n
    movq %r13, %r15
    imulq %r13, %r15

    // nminus2 = n - 2
    movq %r13, %r8
    subq $2, %r8

    // constants
    movsd .Lconst_125(%rip), %xmm15
    movsd .Lconst_25(%rip), %xmm14

    // t = 0
    xorl %eax, %eax

.Lt_loop:
    cmpq %r14, %rax
    jge .Ldone

    // Phase 1: B from A
    UPDATE_BLOCK rbx, r12

    // Phase 2: A from B
    UPDATE_BLOCK r12, rbx

    incq %rax
    jmp .Lt_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
.Lconst_125:
    .double 0.125
.Lconst_25:
    .double 0.25
