    .text
    .globl sort8
    .type sort8, @function

// NET array as pairs of int16_t (since indices are 0..7), packed as 32-bit words
    .section .rodata
    .align 16
net_pairs:
    .word 0, 1
    .word 2, 3
    .word 4, 5
    .word 6, 7
    .word 0, 2
    .word 1, 3
    .word 4, 6
    .word 5, 7
    .word 1, 2
    .word 5, 6
    .word 0, 4
    .word 3, 7
    .word 1, 5
    .word 2, 6
    .word 1, 4
    .word 3, 6
    .word 2, 4
    .word 3, 5
    .word 3, 4
    // total 19 pairs = 38 words = 76 bytes, padded

    .text
sort8:
    // rdi = n, rsi = a
    // save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorl %r12d, %r12d            // g = 0
.Louter:
    cmpq %r12, %rdi
    jle .Ldone                   // if g >= n, done

    // v = a + g
    leaq (%rsi,%r12,8), %r13     // r13 = v

    // inner loop: c = 0..18, use r14d as c
    xorl %r14d, %r14d
.Linner:
    // load pair indices from net_pairs
    leaq net_pairs(%rip), %rax
    movzwl (%rax,%r14,4), %r15d   // lo_index = net_pairs[c].lo
    movzwl 2(%rax,%r14,4), %ebp   // hi_index = net_pairs[c].hi

    // load v[lo] and v[hi]
    movq (%r13,%r15,8), %rbx      // lo = v[lo_index]
    movq (%r13,%rbp,8), %rcx      // hi = v[hi_index]

    cmpq %rcx, %rbx
    jle .Lno_swap

    // swap
    movq %rcx, (%r13,%r15,8)
    movq %rbx, (%r13,%rbp,8)

.Lno_swap:
    inc %r14d
    cmpl $19, %r14d
    jl .Linner

    // next block
    addq $8, %r12
    jmp .Louter

.Ldone:
    // restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size sort8, .-sort8
