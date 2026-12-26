/* void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64: rdi = n, rsi = a, rdx = out
 * out[i] = a[0] + a[1] + ... + a[i]   (64-bit wrapping arithmetic)
 *
 * SSE2 main loop processes two elements per iteration; a scalar
 * tail handles the final element when n is odd.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xor     %eax, %eax              # i = 0
    pxor    %xmm3, %xmm3            # carry: running total in both qword lanes

.Lpair_loop:
    lea     2(%rax), %r9            # r9 = i + 2
    cmp     %rdi, %r9
    jg      .Ltail                  # if i + 2 > n, fewer than two left

    movdqu  (%rsi,%rax,8), %xmm0    # xmm0 = [a[i],   a[i+1]]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               # xmm1 = [0,      a[i]]
    paddq   %xmm1, %xmm0            # xmm0 = [a[i],   a[i] + a[i+1]]
    paddq   %xmm3, %xmm0            # add carry to both lanes
    movdqu  %xmm0, (%rdx,%rax,8)    # store out[i], out[i+1]

    pshufd  $0xEE, %xmm0, %xmm3     # carry = [s1, s1], s1 = out[i+1]

    add     $2, %rax
    jmp     .Lpair_loop

.Ltail:
    cmp     %rdi, %rax              # any element left?
    jge     .Ldone
    movq    %xmm3, %r8              # r8 = running total
    mov     (%rsi,%rax,8), %rcx
    add     %rcx, %r8
    mov     %r8, (%rdx,%rax,8)

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
