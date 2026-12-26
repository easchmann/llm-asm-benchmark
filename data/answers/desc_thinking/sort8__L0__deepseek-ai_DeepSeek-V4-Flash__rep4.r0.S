    .text
    .globl sort8
    .type sort8, @function

// NET array as 32-bit constants (pairs in separate arrays for compact encoding)
    .section .rodata
    .align 16
net_low:
    .long 0,2,4,6,0,1,4,5,1,5,0,3,1,2,1,3,2,3,3
net_high:
    .long 1,3,5,7,2,3,6,7,2,6,4,7,5,6,4,6,4,5,4

sort8:
    // rdi = n, rsi = a
    // pointers: rdx = g-loop index
    // Use xmm0-xmm7 for temporary storage, xmm8+ for loads

    xorl %edx, %edx                // g = 0
.Louter:
    cmpq %rdx, %rdi
    jle .Ldone                     // if g >= n, done

    // v = a + g
    leaq (%rsi,%rdx,8), %r8        // r8 = v

    // load all 8 elements into xmm registers: xmm0..xmm7
    movdqu (%r8), %xmm0
    movdqu 16(%r8), %xmm1
    movdqu 32(%r8), %xmm2
    movdqu 48(%r8), %xmm3

    // inner loop: for c = 0..18
    xorl %ecx, %ecx                // c = 0
.Linner:
    // load indices
    movslq net_low(,%rcx,4), %rax  // lo_index
    movslq net_high(,%rcx,4), %rbx // hi_index

    // load lo and hi values (via SSE selects, but we'll use scalar since indices are constant in loop)
    // Instead, since indices are small fixed, use direct loads from v:
    movq (%r8,%rax,8), %r9         // lo = v[lo]
    movq (%r8,%rbx,8), %r10        // hi = v[hi]

    cmpq %r10, %r9
    jle .Lno_swap                  // if lo <= hi, skip

    // swap
    movq %r10, (%r8,%rax,8)
    movq %r9, (%r8,%rbx,8)

.Lno_swap:
    inc %ecx
    cmpl $19, %ecx
    jl .Linner

    // next block (g += 8)
    addq $8, %rdx
    jmp .Louter

.Ldone:
    ret
    .size sort8, .-sort8
