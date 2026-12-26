/* void fft(long n, const double *tw, const double *x, double *y)
 * x86-64 System V, GNU as (AT&T). Scalar SSE2 only.
 *
 * Register map after prologue:
 *   r8  = n
 *   r9  = tw
 *   r10 = x          (only used during bit reversal)
 *   r11 = y
 *   r12 = n*16       (byte end of array; bits during bit reversal)
 *   r13 = len
 *   r14 = half       (count of butterflies per block)
 *   r15 = step*16    (twiddle byte stride; starts at n*8, halves per stage)
 *   rbx = len*16     (block byte stride)
 *   rbp = block base byte offset
 *   rdi = half*16    (byte distance from a to b)
 *   rax = a byte offset, rdx = b byte offset, rsi = twiddle byte offset
 */

    .text
    .globl  fft
    .type   fft, @function

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # tw
    mov     %rdx, %r10              # x
    mov     %rcx, %r11              # y

    # bits = log2(n), stored in r12
    mov     $1, %eax
    xor     %ecx, %ecx
bits_loop:
    cmp     %r8, %rax
    jge     bits_done
    add     %rax, %rax
    inc     %rcx
    jmp     bits_loop
bits_done:
    mov     %rcx, %r12

    # bit-reversal permutation: y[rev(i)] = x[i]
    xor     %r13d, %r13d            # i = 0
br_outer:
    cmp     %r8, %r13
    jge     br_done
    xor     %r14d, %r14d            # r = 0
    mov     %r13, %rax              # t = i
    mov     %r12, %rcx              # counter = bits
    test    %rcx, %rcx
    jz      br_copy
br_rev:
    shl     $1, %r14
    mov     %rax, %rdx
    and     $1, %edx
    or      %rdx, %r14
    shr     $1, %rax
    dec     %rcx
    jnz     br_rev
br_copy:
    mov     %r13, %rax
    shl     $4, %rax
    movups  (%r10, %rax), %xmm0     # x[i]
    mov     %r14, %rax
    shl     $4, %rax
    movups  %xmm0, (%r11, %rax)     # y[r]
    inc     %r13
    jmp     br_outer
br_done:

    # n*16 (end byte offset)
    mov     %r8, %r12
    shl     $4, %r12

    # step*16 for len=2: (n/2)*16 = n*8
    mov     %r8, %r15
    shl     $3, %r15

    mov     $2, %r13                # len = 2

stage:
    cmp     %r8, %r13
    jg      done
    mov     %r13, %rdi              # half*16 bytes = len*8
    shl     $3, %rdi
    mov     %r13, %r14
    shr     $1, %r14                # half (count)
    mov     %r13, %rbx              # block stride bytes = len*16
    shl     $4, %rbx
    xor     %ebp, %ebp              # block base = 0

blk:
    cmp     %r12, %rbp
    jae     stage_next
    mov     %rbp, %rax              # a offset for j = 0
    xor     %esi, %esi              # twiddle offset for j = 0
    mov     %r14, %rcx              # j count = half

bf:
    lea     (%rax, %rdi), %rdx      # b offset = a offset + half*16

    movsd   (%r9, %rsi), %xmm0      # wr
    movsd   8(%r9, %rsi), %xmm1     # wi
    movsd   (%r11, %rdx), %xmm2     # br
    movsd   8(%r11, %rdx), %xmm3    # bi

    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4            # wr*br
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5            # wi*bi
    subsd   %xmm5, %xmm4            # tr = wr*br - wi*bi

    mulsd   %xmm3, %xmm0            # wr*bi
    mulsd   %xmm2, %xmm1            # wi*br
    addsd   %xmm1, %xmm0            # ti = wr*bi + wi*br

    movsd   (%r11, %rax), %xmm2     # ar
    movsd   8(%r11, %rax), %xmm3    # ai

    movapd  %xmm2, %xmm5
    subsd   %xmm4, %xmm5            # ar - tr
    movapd  %xmm3, %xmm1
    subsd   %xmm0, %xmm1            # ai - ti
    movsd   %xmm5, (%r11, %rdx)     # b[0]
    movsd   %xmm1, 8(%r11, %rdx)    # b[1]

    addsd   %xmm4, %xmm2            # ar + tr
    addsd   %xmm0, %xmm3            # ai + ti
    movsd   %xmm2, (%r11, %rax)     # a[0]
    movsd   %xmm3, 8(%r11, %rax)    # a[1]

    add     $16, %rax
    add     %r15, %rsi
    dec     %rcx
    jnz     bf

    add     %rbx, %rbp
    jmp     blk

stage_next:
    shr     $1, %r15                # step halves
    add     %r13, %r13              # len doubles
    jmp     stage

done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
