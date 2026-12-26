.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* System V AMD64 calling convention:
     *   rdi = n (long)
     *   rsi = a (const long *)
     *   rdx = out (long *)
     *
     * We use:
     *   rax = running sum (return value register, caller-saved)
     *   rcx = loop index i (caller-saved)
     *   r8  = temporary for loaded element (caller-saved)
     */

    xorq    %rax, %rax        # rax = 0 (running sum)
    xorq    %rcx, %rcx        # rcx = 0 (index i)

.Lloop:
    movq    (%rsi, %rcx, 8), %r8   # r8 = a[i]
    addq    %r8, %rax              # rax += a[i]
    movq    %rax, (%rdx, %rcx, 8)  # out[i] = rax
    incq    %rcx                   # i++
    cmpq    %rdi, %rcx             # compare i with n
    jl      .Lloop                 # if i < n, continue

    ret

.size prefix_sum, .-prefix_sum
