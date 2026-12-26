    .text
    .globl sort8
    .type sort8, @function

// Sorting network for 8 elements
// NET table: pairs of indices
    .section .rodata
    .align 16
NET:
    .long 0, 1
    .long 2, 3
    .long 4, 5
    .long 6, 7
    .long 0, 2
    .long 1, 3
    .long 4, 6
    .long 5, 7
    .long 1, 2
    .long 5, 6
    .long 0, 4
    .long 3, 7
    .long 1, 5
    .long 2, 6
    .long 1, 4
    .long 3, 6
    .long 2, 4
    .long 3, 5
    .long 3, 4

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          // n
    movq    %rsi, %r13          // a
    xorl    %r12d, %r12d        // g = 0

.Lloop_group:
    cmpq    %r14, %r12
    jge     .Ldone

    leaq    (%r13,%r12,8), %r15 // v = a + g
    xorl    %ebx, %ebx          // c = 0
    leaq    NET(%rip), %rdx     // NET table pointer

.Lloop_net:
    cmpl    $19, %ebx
    jge     .Lgroup_done

    // load pair indices: NET[c][0] and NET[c][1]
    movslq  (%rdx,%rbx,4), %rax     // NET[c][0]
    movslq  4(%rdx,%rbx,4), %rcx    // NET[c][1]

    // load v[i] and v[j]
    movq    (%r15,%rax,8), %r8      // lo = v[i]
    movq    (%r15,%rcx,8), %r9      // hi = v[j]

    cmpq    %r8, %r9
    jge     .Lno_swap

    // swap
    movq    %r9,  (%r15,%rax,8)
    movq    %r8,  (%r15,%rcx,8)

.Lno_swap:
    incl    %ebx
    jmp     .Lloop_net

.Lgroup_done:
    addq    $8, %r12
    jmp     .Lloop_group

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size sort8, .-sort8
