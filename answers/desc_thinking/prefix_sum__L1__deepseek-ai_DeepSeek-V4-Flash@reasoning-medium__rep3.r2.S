    .text
    .globl prefix_sum
    .type prefix_sum, @function

// void prefix_sum(long n, const long *a, long *out)
// rdi = n, rsi = a, rdx = out

prefix_sum:
    xor %eax, %eax              // total = 0

    // Process 2 elements at a time with AVX.
    mov %rdi, %r8
    shr $1, %r8                 // r8 = n / 2
    mov %rdi, %r9
    and $1, %r9                 // r9 = n % 2

    test %r8, %r8
    jz .L_tail

.L_loop2:
    vmovdqu (%rsi), %xmm0       // xmm0 = [a[i], a[i+1]]
    vpslldq $8, %xmm0, %xmm1    // xmm1 = [0, a[i]]
    vpaddq %xmm1, %xmm0, %xmm0  // xmm0 = [a[i], a[i]+a[i+1]]

    vmovq %rax, %xmm2
    vpunpcklqdq %xmm2, %xmm2, %xmm2 // xmm2 = [total, total]
    vpaddq %xmm2, %xmm0, %xmm0  // xmm0 = [total+a[i], total+a[i]+a[i+1]]

    vmovdqu %xmm0, (%rdx)       // store two results

    vpextrq $1, %xmm0, %rax     // total = high qword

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
