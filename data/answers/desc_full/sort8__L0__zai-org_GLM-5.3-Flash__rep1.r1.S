# sort8.S — GNU assembler, AT&T syntax, x86-64 System V (Linux)
#
# void sort8(long n, long *a)
#   rdi = n  (positive multiple of 8)
#   rsi = a
#
# Applies the fixed 19-comparator sorting network to each group of 8
# elements, entirely in registers, branchlessly:
#     T = A; if (A > B) { A = B; B = T; }    (min -> A, max -> B)
#
# Register map:
#   rdi = n, converted once to rdx = n*8 (remaining bytes)
#   rsi = current group pointer, advancing by 64 each iteration
#   rbp = swap temp for compare-exchange
#   v[0]=rax  v[1]=r9   v[2]=r10  v[3]=r11
#   v[4]=r12  v[5]=r13  v[6]=r14  v[7]=r15
#   (rbx, r12..r15 are callee-saved and pushed in the prologue;
#    rbx is unused but saved for stack alignment.)

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4

# CX a, b : branchless signed compare-exchange; min goes to \a (the
# lower network index), max to \b (the higher network index).
.macro CX a, b
    movq   \a, %rbp            # T = A
    cmpq   \b, \a              # flags = A - B (signed)
    cmovg  \b, \a              # if A > B: A = B   (min)
    cmovg  %rbp, \b            # if A > B: B = old A (max)
.endm

sort8:
    /* prologue: save callee-saved registers; rbx pairs with the
       return address for 16-byte stack alignment */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp

    /* rdx = n * 8  -> total number of bytes (n is a multiple of 8,
       so this is also a multiple of 64 = group size in bytes) */
    lea    (%rdi,%rdi), %rdx     # rdx = 2n
    shl    $2, %rdx              # rdx = 8n

    /* rdi was the only arg on the stack side we needed; rsi = a.
       Proceed: loop while bytes remain. */
    .p2align 5
.Lloop:
    /* load the 8 elements of the current group */
    mov    0(%rsi),  %rax        # v0
    mov    8(%rsi),  %r9         # v1
    mov    16(%rsi), %r10        # v2
    mov    24(%rsi), %r11        # v3
    mov    32(%rsi), %r12        # v4
    mov    40(%rsi), %r13        # v5
    mov    48(%rsi), %r14        # v6
    mov    56(%rsi), %r15        # v7

    /* ---- 19-stage sorting network (NET), min -> lower index ---- */
    CX     %rax, %r9             # (0,1)
    CX     %r10, %r11            # (2,3)
    CX     %r12, %r13            # (4,5)
    CX     %r14, %r15            # (6,7)
    CX     %rax, %r10            # (0,2)
    CX     %r9,  %r11            # (1,3)
    CX     %r12, %r14            # (4,6)
    CX     %r13, %r15            # (5,7)
    CX     %r9,  %r10            # (1,2)
    CX     %r13, %r14            # (5,6)
    CX     %rax, %r12            # (0,4)
    CX     %r11, %r15            # (3,7)
    CX     %r9,  %r13            # (1,5)
    CX     %r10, %r14            # (2,6)
    CX     %r9,  %r12            # (1,4)
    CX     %r11, %r14            # (3,6)
    CX     %r10, %r12            # (2,4)
    CX     %r11, %r13            # (3,5)
    CX     %r11, %r12            # (3,4)

    /* store the sorted group back */
    mov    %rax, 0(%rsi)
    mov    %r9,  8(%rsi)
    mov    %r10, 16(%rsi)
    mov    %r11, 24(%rsi)
    mov    %r12, 32(%rsi)
    mov    %r13, 40(%rsi)
    mov    %r14, 48(%rsi)
    mov    %r15, 56(%rsi)

    /* advance to next group; consume 64 bytes of rdx */
    add    $64, %rsi
    sub    $64, %rdx
    jnz    .Lloop

    /* epilogue */
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size   sort8, .-sort8
