/* void prefix_sum(long n, const long *a, long *out)
 *
 * SSE2 implementation: processes two 64-bit elements per iteration,
 * then handles an odd trailing element with scalar code.
 *
 *   rdi = n, rsi = a, rdx = out
 *   xmm2 = carry, broadcast to both qword lanes
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    pxor    %xmm2, %xmm2            # carry = 0 in both lanes
    xor     %ecx, %ecx              # i = 0

.Lpair:
    lea     2(%rcx), %r9            # r9 = i + 2
    cmp     %rdi, %r9
    jg      .Ltail                  # if i + 2 > n, fewer than 2 elements remain

    movdqu  (%rsi,%rcx,8), %xmm0    # xmm0 = [a[i], a[i+1]]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               # xmm1 = [0, a[i]]
    paddq   %xmm1, %xmm0            # xmm0 = [a[i], a[i] + a[i+1]]
    paddq   %xmm2, %xmm0            # add carry to both lanes
    movdqu  %xmm0, (%rdx,%rcx,8)    # store out[i], out[i+1]
    pshufd  $0xEE, %xmm0, %xmm2     # carry = broadcast of high qword (new running sum)

    mov     %r9, %rcx               # i += 2
    jmp     .Lpair

.Ltail:
    cmp     %rdi, %rcx
    jge     .Ldone                  # no element left
    movq    %xmm2, %rax             # rax = running sum s
    add     (%rsi,%rcx,8), %rax     # s += a[i]
    mov     %rax, (%rdx,%rcx,8)     # out[i] = s

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
