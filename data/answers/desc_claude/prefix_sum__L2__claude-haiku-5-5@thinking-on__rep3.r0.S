/* prefix_sum: out[i] = a[0] + ... + a[i]
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Processes two 64-bit elements per iteration with SSE2 and handles
 * an odd trailing element with scalar code. Signed overflow wraps,
 * matching two's-complement behavior.
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    xor     %ecx, %ecx              # i = 0
    pxor    %xmm3, %xmm3            # carry in all lanes = 0

.Lvec:
    lea     2(%rcx), %rax           # need i+2 <= n
    cmp     %rdi, %rax
    jg      .Ltail

    movdqu  (%rsi,%rcx,8), %xmm0    # xmm0 = [a[i],   a[i+1]]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               # xmm1 = [0,      a[i]]
    paddq   %xmm1, %xmm0            # xmm0 = [a[i],   a[i]+a[i+1]]
    paddq   %xmm3, %xmm0            # add running carry to both lanes
    movdqu  %xmm0, (%rdx,%rcx,8)    # store out[i], out[i+1]
    pshufd  $0xEE, %xmm0, %xmm3     # carry = [hi, hi] for next iteration

    add     $2, %rcx
    jmp     .Lvec

.Ltail:
    cmp     %rdi, %rcx              # any element left?
    jge     .Ldone
    movq    %xmm3, %rax             # rax = running sum so far
    add     (%rsi,%rcx,8), %rax
    mov     %rax, (%rdx,%rcx,8)

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
