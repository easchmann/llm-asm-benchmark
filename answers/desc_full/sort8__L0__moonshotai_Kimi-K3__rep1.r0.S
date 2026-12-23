/* sort8.s — in-place 8-element sorting network applied to each
   group of 8 consecutive signed 64-bit (long) elements.
   System V AMD64 calling convention:
     rdi = n   (positive multiple of 8)
     rsi = a   (base pointer)
   GNU as, AT&T syntax, x86-64 Linux. No external calls. */

    .text
    .globl  sort8
    .type   sort8, @function

/* Compare-exchange: ensure %lo <= %hi (signed).
   Uses rbx as scratch. */
.macro CMPXCHG lo, hi
    movq    \lo, %rbx
    cmpq    \hi, \lo          # flags = lo - hi
    cmovgq  \hi, \lo          # if lo > hi: lo = hi
    cmovgq  %rbx, \hi         # if lo > hi: hi = old lo
.endm

sort8:
    pushq   %rbx
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone

    leaq    (%rsi,%rdi,8), %rdi     # rdi = end pointer (a + n elements)

/* Register map for the 8 values of the current group:
     v0=rax  v1=rcx  v2=rdx  v3=r8
     v4=r9   v5=r10  v6=r11  v7=r12 */

    .p2align 4
.Lloop:
    movq    (%rsi), %rax
    movq    8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %r12

    CMPXCHG %rax, %rcx          #  0: {0,1}
    CMPXCHG %rdx, %r8           #  1: {2,3}
    CMPXCHG %r9,  %r10          #  2: {4,5}
    CMPXCHG %r11, %r12          #  3: {6,7}
    CMPXCHG %rax, %rdx          #  4: {0,2}
    CMPXCHG %rcx, %r8           #  5: {1,3}
    CMPXCHG %r9,  %r11          #  6: {4,6}
    CMPXCHG %r10, %r12          #  7: {5,7}
    CMPXCHG %rcx, %rdx          #  8: {1,2}
    CMPXCHG %r10, %r11          #  9: {5,6}
    CMPXCHG %rax, %r9           # 10: {0,4}
    CMPXCHG %r8,  %r12          # 11: {3,7}
    CMPXCHG %rcx, %r10          # 12: {1,5}
    CMPXCHG %rdx, %r11          # 13: {2,6}
    CMPXCHG %rcx, %r9           # 14: {1,4}
    CMPXCHG %r8,  %r11          # 15: {3,6}
    CMPXCHG %rdx, %r9           # 16: {2,4}
    CMPXCHG %r8,  %r10          # 17: {3,5}
    CMPXCHG %r8,  %r9           # 18: {3,4}

    movq    %rax, (%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %r12, 56(%rsi)

    addq    $64, %rsi           # next group of 8 longs
    cmpq    %rdi, %rsi
    jb      .Lloop

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
