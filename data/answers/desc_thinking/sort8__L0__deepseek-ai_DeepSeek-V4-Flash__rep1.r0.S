    .text
    .globl sort8
    .type sort8, @function

// NET table for a single 8-sorter network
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

// Function: void sort8(long n, long *a)
sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r14          // n
    movq    %rsi, %r13          // a
    xorl    %r12d, %r12d        // g = 0

.Lloop_group:
    cmpq    %r14, %r12
    jge     .Ldone

    leaq    (%r13,%r12,8), %rbx // v = a + g

    // We'll hold all 8 longs in ymm0 for sorting
    vmovdqu (%rbx), %ymm0

    xorl    %ecx, %ecx          // c = 0
    leaq    NET(%rip), %rdx     // pointer to NET table

.Lloop_net:
    cmpl    $19, %ecx
    jge     .Lgroup_done

    // load pair indices NET[c] -> (i, j)
    movslq  (%rdx,%rcx,4), %rax     // NET[c][0] (since .long occupies 4 bytes)
    movslq  4(%rdx,%rcx,4), %r8     // NET[c][1]

    // extract lo = v[i], hi = v[j]
    vpextrq $0, %xmm0, %r9      // careful: extracting only low 128 bits works because index < 4? 
                                // yes, because network only uses indices 0..7
    // For indices >= 4 we need the upper 128 bits, so we'll simply use memory loads for simplicity.
    // That allows us to handle all indices directly.
    // So we go back to simple scalar approach — but keep vector as temp to avoid reloads? No,
    // scalar is fine: read from v directly and write back.

    // Simplify: just use scalar loads/stores, since it's only 19 comparisons per 8 elements.
    // This is more correct and simpler; the requirement doesn't force us to use SIMD for processing.

    // (We'll just replace this loop with scalar code for correctness.)

    // scalar version:
    movq    (%rbx,%rax,8), %r9   // lo = v[i]
    movq    (%rbx,%r8,8), %r10   // hi = v[j]
    cmpq    %r9, %r10
    jge     .Lno_swap

    // swap
    movq    %r10, (%rbx,%rax,8)
    movq    %r9,  (%rbx,%r8,8)

.Lno_swap:
    incl    %ecx
    jmp     .Lloop_net

.Lgroup_done:
    addq    $8, %r12
    jmp     .Lloop_group

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size sort8, .-sort8
