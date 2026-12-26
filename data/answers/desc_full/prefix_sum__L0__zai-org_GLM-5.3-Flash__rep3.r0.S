# void prefix_sum(long n, const long *a, long *out)
# Computes a running (prefix) sum of a[] and stores each partial
# sum into out[].  n >= 1, buffers do not overlap.
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = a   (const long*, 8 bytes per element)
#   rdx = out (long*, 8 bytes per element)

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # Handle empty/trivial count defensively (spec says n >= 1).
    testq   %rdi, %rdi
    je      .Ldone

    # %rcx = remaining element count
    movq    %rdi, %rcx
    # %rax = running sum, starts at 0
    xorl    %eax, %eax

    # ---- Main loop: process 4 elements per iteration ----
.Lblock4:
    cmpq    $4, %rcx
    jb      .Ltail

    addq    0(%rsi), %rax
    movq    %rax, 0(%rdx)
    addq    8(%rsi), %rax
    movq    %rax, 8(%rdx)
    addq    16(%rsi), %rax
    movq    %rax, 16(%rdx)
    addq    24(%rsi), %rax
    movq    %rax, 24(%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lblock4

    # ---- Tail: remaining 1-3 elements ----
.Ltail:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Ltail

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum
    .section .note.GNU-stack,"",@progbits
