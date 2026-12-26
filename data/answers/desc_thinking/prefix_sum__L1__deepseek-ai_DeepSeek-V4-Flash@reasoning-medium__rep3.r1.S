    .text
    .globl prefix_sum
    .type prefix_sum, @function

// void prefix_sum(long n, const long *a, long *out)
// rdi = n, rsi = a, rdx = out

prefix_sum:
    xor %eax, %eax              // total = 0

    // Process 2 elements at a time with SSE2.
    mov %rdi, %r8
    shr $1, %r8                 // r8 = n / 2
    mov %rdi, %r9
    and $1, %r9                 // r9 = n % 2

    test %r8, %r8
    jz .L_tail

.L_loop2:
    movdqu (%rsi), %xmm0        // xmm0 = [a0, a1]
    pslldq $8, %xmm0, %xmm1     // xmm1 = [0, a0]
    paddq %xmm1, %xmm0          // xmm0 = [a0, a0+a1]

    movq %rax, %xmm2
    punpcklqdq %xmm2, %xmm2     // xmm2 = [total, total]
    paddq %xmm2, %xmm0          // xmm0 = [total+a0, total+a0+a1]

    movdqu %xmm0, (%rdx)        // store 2 result longs

    // total = high qword of xmm0 = total + a0 + a1
    movdqa %xmm0, %xmm1
    punpckhqdq %xmm1, %xmm1     // duplicate high qword to low
    movq %xmm1, %rax

    add $16, %rsi
    add $16, %rdx
    dec %r8
    jnz .L_loop2

.L_tail:
    test %r9, %r9
    jz .L_done

.L_tail_loop:
    mov (%rsi), %rcx
    add %rcx, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %r9
    jnz .L_tail_loop

.L_done:
    ret

.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
