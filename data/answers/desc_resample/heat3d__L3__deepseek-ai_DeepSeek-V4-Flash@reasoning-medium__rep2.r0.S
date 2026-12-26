/* heat3d implementation for x86-64 Linux, AT&T syntax */
    .text
    .globl heat3d
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # tsteps
    mov %rsi, %r13          # n
    mov %rdx, %r14          # A
    mov %rcx, %r15          # B

    # rbx = n^2
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx

    # rbp = n-1  (loop upper bound for interior indices)
    mov %r13, %rax
    sub $1, %rax
    mov %rax, %rbp

    # constants for stencil
    movsd .LC0(%rip), %xmm8   # 0.25
    movsd .LC1(%rip), %xmm9   # 0.125

    # outer loop over tsteps
1:
    # sweep A -> B
    SWEEP %r14, %r15
    # sweep B -> A
    SWEEP %r15, %r14

    dec %r12
    jnz 1b

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    # macro to perform one full sweep
    .macro SWEEP src, dst
    mov $1, %r10            # i = 1
i_loop_\@:
    cmp %rbp, %r10          # while i < n-1
    jge i_end_\@

    # src_i_base = src + i*n^2
    mov %r10, %rax
    imul %rbx, %rax
    add \src, %rax
    mov %rax, %r8
    # dst_i_base = dst + i*n^2
    mov %r10, %rax
    imul %rbx, %rax
    add \dst, %rax
    mov %rax, %r9

    mov $1, %r11            # j = 1
j_loop_\@:
    cmp %rbp, %r11
    jge j_end_\@

    # src_j_base = r8 + j*n
    mov %r11, %rax
    imul %r13, %rax
    add %r8, %rax
    mov %rax, %rcx
    # dst_j_base = r9 + j*n
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax
    mov %rax, %rdx

    mov $1, %rdi            # k = 1
k_loop_\@:
    cmp %rbp, %rdi
    jge k_end_\@

    # load center
    mov %rcx, %rax
    add %rdi, %rax
    movsd (%rax), %xmm0
    # left
    movsd -8(%rax), %xmm1
    # right
    movsd 8(%rax), %xmm2
    # up (i-1)
    mov %rcx, %rsi
    add %rdi, %rsi
    sub %rbx, %rsi
    movsd (%rsi), %xmm3
    # down (i+1)
    mov %rcx, %rsi
    add %rdi, %rsi
    add %rbx, %rsi
    movsd (%rsi), %xmm4
    # front (j-1)
    mov %rcx, %rsi
    add %rdi, %rsi
    sub %r13, %rsi
    movsd (%rsi), %xmm5
    # back (j+1)
    mov %rcx, %rsi
    add %rdi, %rsi
    add %r13, %rsi
    movsd (%rsi), %xmm6

    # sum of six neighbours
    movapd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    # result = 0.25*center + 0.125*sum
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm0

    # store to dst
    mov %rdx, %rax
    add %rdi, %rax
    movsd %xmm0, (%rax)

    inc %rdi
    jmp k_loop_\@
k_end_\@:
    inc %r11
    jmp j_loop_\@
j_end_\@:
    inc %r10
    jmp i_loop_\@
i_end_\@:
    .endm

    .section .rodata
.LC0:
    .double 0.25
.LC1:
    .double 0.125
