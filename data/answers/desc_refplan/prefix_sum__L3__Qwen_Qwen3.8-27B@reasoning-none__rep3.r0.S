/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Computes inclusive prefix sums: out[i] = a[0] + a[1] + ... + a[i]
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a
 *   rdx = out
 */

    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    /*
     * Arguments:
     *   rdi = n
     *   rsi = a
     *   rdx = out
     *
     * We'll use:
     *   rax = running sum
     *   r8  = loop counter (i)
     *   rsi = a pointer (incremented)
     *   rdx = out pointer (incremented)
     *   rdi = n (loop bound)
     */

    xor     rax, rax          # running sum = 0
    xor     r8, r8            # i = 0

.Lloop:
    mov     r9, [rsi]         # r9 = a[i]
    add     rax, r9           # rax += a[i]
    mov     [rdx], rax        # out[i] = rax

    add     rsi, 8            # a += 8
    add     rdx, 8            # out += 8
    inc     r8                # i++

    cmp     r8, rdi           # compare i with n
    jl      .Lloop            # if i < n, continue

    ret

    .size prefix_sum, .-prefix_sum
