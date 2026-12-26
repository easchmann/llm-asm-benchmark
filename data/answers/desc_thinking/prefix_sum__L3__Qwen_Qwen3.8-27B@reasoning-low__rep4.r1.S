    .text
    .globl prefix_sum
    .type  prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
#
# Computes out[i] = a[0] + a[1] + ... + a[i]
# Processes 2 elements per iteration.

prefix_sum:
    movq    rax, rdi              # rax = n
    movq    rcx, rsi              # rcx = a (input pointer)
    movq    r8, rdx               # r8  = out (output pointer)
    xorq    r10, r10              # r10 = running sum (starts at 0)

    # Number of full 2-element groups
    shrq    rax, $1
    jz      .Ltail

.Lmain_loop:
    movq    r11, (rcx)            # r11 = a[0]
    movq    r9, 8(rcx)            # r9  = a[1]
    addq    rcx, $16

    # Compute inclusive prefix sums for the pair:
    #   s0 = running_sum + a[0]
    #   s1 = s0 + a[1]
    addq    r11, r10              # r11 = a[0] + running_sum = s0
    addq    r9, r11               # r9  = a[1] + s0 = s1
    movq    r10, r9               # r10 = s1 (new running sum)

    movq    r11, (r8)             # out[0] = s0
    movq    r9, 8(r8)             # out[1] = s1
    addq    r8, $16

    decq    rax
    jnz     .Lmain_loop

# --- Tail: handle the single remaining element if n is odd ---
.Ltail:
    testq   $1, rdi
    jz      .Ldone

    movq    r11, (rcx)
    addq    r10, r11
    movq    r10, (r8)

.Ldone:
    ret

    .size prefix_sum, . - prefix_sum
