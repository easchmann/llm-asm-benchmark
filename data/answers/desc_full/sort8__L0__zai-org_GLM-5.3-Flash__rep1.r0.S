# sort8.S — GNU assembler, AT&T syntax, x86-64 System V (Linux)
#
# void sort8(long n, long *a)
#   rdi = a (long*), rsi = n (positive multiple of 8)
#
# Sorts a in place using a batcher-style fixed sorting network of 19
# compare-exchange stages applied to each aligned group of 8 elements.
# Each group's 8 values are held in registers; every stage compares two
# registers and swaps them conditionally and branchlessly:
#
#     T = A; if (A > B) { A = B; B = T; }        (min -> A, max -> B)
#
# Register map per group:
#   v[0]=rax  v[1]=rdx  v[2]=rsi  v[3]=r8
#   v[4]=r9   v[5]=r10  v[6]=r11  v[7]=rbx
#   temp=rbp, current ptr=rdi, end ptr=rcx

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4

# CX a, b : conditional compare-exchange on registers \a (lo slot)
# and \b (hi slot). Signed 64-bit comparison.
.macro CX a, b
    movq   \a, %rbp            # T = A
    cmpq   \b, \a              # flags = A - B
    cmovg  \b, \a              # if A > B: A = min
    cmovg  %rbp, \b            # if A > B: B = max
.endm

sort8:
    /* prologue: save callee-saved registers we use */
    push   %rbx
    push   %rbp

    /* end = a + n (element pointer, n longs = n*8 bytes) */
    lea    (%rdi,%rsi,8), %rcx

    .p2align 5
.Lloop:
    /* load the 8 elements of the group */
    mov    0(%rdi),  %rax          # v0 -> rax
    mov    8(%rdi),  %rdx          # v1 -> rdx
    mov    16(%rdi), %rsi          # v2 -> rsi
    mov    24(%rdi), %r8           # v3 -> r8
    mov    32(%rdi), %r9           # v4 -> r9
    mov    40(%rdi), %r10          # v5 -> r10
    mov    48(%rdi), %r11          # v6 -> r11
    mov    56(%rdi), %rbx          # v7 -> rbx

    /* 19-stage sorting network (NET), min -> lower index */
    CX     %rax, %rdx              # (0,1)
    CX     %rsi, %r8               # (2,3)
    CX     %r9,  %r10              # (4,5)
    CX     %r11, %rbx              # (6,7)
    CX     %rax, %rsi              # (0,2)
    CX     %rdx, %r8               # (1,3)
    CX     %r9,  %r11              # (4,6)
    CX     %r10, %rbx              # (5,7)
    CX     %rdx, %rsi              # (1,2)
    CX     %r10, %r11              # (5,6)
    CX     %rax, %r9               # (0,4)
    CX     %r8,  %rbx              # (3,7)
    CX     %rdx, %r10              # (1,5)
    CX     %rsi, %r11              # (2,6)
    CX     %rdx, %r9               # (1,4)
    CX     %r8,  %r11              # (3,6)
    CX     %rsi, %r9               # (2,4)
    CX     %r8,  %r10              # (3,5)
    CX     %r8,  %r9               # (3,4)

    /* store the sorted group back */
    mov    %rax, 0(%rdi)
    mov    %rdx, 8(%rdi)
    mov    %rsi, 16(%rdi)
    mov    %r8,  24(%rdi)
    mov    %r9,  32(%rdi)
    mov    %r10, 40(%rdi)
    mov    %r11, 48(%rdi)
    mov    %rbx, 56(%rdi)

    /* advance to next group of 8 and loop while ptr < end */
    add    $64, %rdi
    cmp    %rcx, %rdi
    jb     .Lloop

    /* epilogue */
    pop    %rbp
    pop    %rbx
    ret

    .size   sort8, .-sort8
