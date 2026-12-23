    .text
    .globl prefix_sum
    .type  prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# System V: %rdi=n, %rsi=a, %rdx=out
#
# Process 4 elements per iteration using a running carry.
# Remaining 1-3 elements handled with scalar tail loop.

prefix_sum:
    xorl    %eax, %eax            # carry = 0

.Lmain_loop:
    cmpq    $4, %rdi
    jb      .Ltail

    # Load and accumulate 4 elements
    movq    (%rsi), %r8           # r8  = a[0]
    addq    %rax, %r8             # r8  = a[0] + carry
    movq    8(%rsi), %r9          # r9  = a[1]
    addq    %r8, %r9              # r9  = a[0] + a[1] + carry
    movq    16(%rsi), %r10        # r10 = a[2]
    addq    %r9, %r10             # r10 = a[0]+a[1]+a[2] + carry
    movq    24(%rsi), %r11        # r11 = a[3]
    addq    %r10, %r11            # r11 = a[0]+a[1]+a[2]+a[3] + carry

    # Store results
    movq    %r8,  (%rdx)
    movq    %r9,  8(%rdx)
    movq    %r10, 16(%rdx)
    movq    %r11, 24(%rdx)

    # Update carry
    movq    %r11, %rax

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4,  %rdi
    jmp     .Lmain_loop

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

.Ltail_loop:
    movq    (%rsi), %r8
    addq    %rax, %r8
    movq    %r8, (%rdx)
    movq    %r8, %rax
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
