.text
.globl fft
fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y

    # Check for n == 1
    cmp $1, %rdi
    jne .L_fft_normal

    # n == 1: copy x to y
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

.L_fft_normal:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # ---- Compute log2(n) -> r15 ----
    mov %rdi, %rax
    xor %r15d, %r15d
.L_log2:
    inc %r15d
    shr %rax
    jnz .L_log2
    dec %r15d                 # log2(n)-1

    # ---- Bit-reversal permutation: y[j] = x[rev(j)] ----
    xor %r8, %r8              # j = 0
.L_br_loop:
    cmp %rdi, %r8
    jge .L_br_done

    # compute bit-reversed(j) -> r11
    mov %r8, %rax
    xor %r11, %r11
    mov %r15d, %r14d          # bit index from log2(n)-1 down to 0

.L_br_bit:
    test %r14d, %r14d
    js .L_br_bit_done

    # extract bit at position r14d
    mov %rax, %rbx
    mov %r14d, %ecx
    shr %cl, %rbx
    and $1, %rbx

    # place at position (log2(n)-1 - r14d)
    mov %r15d, %edx
    sub %r14d, %edx
    mov %edx, %ecx
    shl %cl, %rbx
    or %rbx, %r11

    dec %r14d
    jmp .L_br_bit
.L_br_bit_done:

    # copy complex value
    lea (%rdx, %r11, 8), %r13       # x[rev] (each complex = 2 doubles = 8 bytes per double, so *8)
    lea (%rcx, %r8, 8), %r14        # y[j]
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd %xmm0, (%r14)
    movsd %xmm1, 8(%r14)

    inc %r8
    jmp .L_br_loop
.L_br_done:

    # ---- Iterative FFT ----
    mov $1, %r12               # length = 1
.L_outer:
    cmp %rdi, %r12
    jge .L_fft_done

    mov %r12, %r13
    shl $1, %r13               # step = 2*length

    xor %r15, %r15             # block start

.L_block:
    xor %rbx, %rbx             # k within block

.L_butter:
    # i0 = r15 + k
    mov %r15, %rax
    add %rbx, %rax
    lea (%rcx, %rax, 8), %r9   # pointer to y[i0]

    # i1 = i0 + length
    mov %rax, %r11
    add %r12, %r11
    lea (%rcx, %r11, 8), %r8   # pointer to y[i1]

    # load w = tw[k] (each complex = 16 bytes)
    mov %rbx, %rax
    shl $4, %rax
    movsd (%rsi, %rax), %xmm2   # w.re
    movsd 8(%rsi, %rax), %xmm3  # w.im

    # load y0
    movsd (%r9), %xmm4
    movsd 8(%r9), %xmm5
    # load y1
    movsd (%r8), %xmm6
    movsd 8(%r8), %xmm7

    # temp = y1 * w
    # (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
    movsd %xmm6, %xmm0
    mulsd %xmm2, %xmm0   # a*c
    movsd %xmm7, %xmm1
    mulsd %xmm3, %xmm1   # b*d
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm8   # temp.re

    movsd %xmm6, %xmm0
    mulsd %xmm3, %xmm0   # a*d
    movsd %xmm7, %xmm1
    mulsd %xmm2, %xmm1   # b*c
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm9   # temp.im

    # y0 + temp -> y0
    movsd %xmm4, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm5, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%r9)

    # y0 - temp -> y1
    movsd %xmm4, %xmm0
    subsd %xmm8, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm5, %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, 8(%r8)

    inc %rbx
    cmp %r12, %rbx
    jl .L_butter

    add %r13, %r15
    cmp %rdi, %r15
    jl .L_block

    mov %r13, %r12
    jmp .L_outer

.L_fft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .note.GNU-stack,"",@progbits
