.globl jacobi2d
.text

jacobi2d:
    cmp $3, %rsi
    jl .Lret
    test %rdi, %rdi
    jle .Lret

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx          # tsteps
    mov %rsi, %r15          # n
    mov %rdx, %r12          # A
    mov %rcx, %r13          # B

    mov %r15, %rbp
    shl $3, %rbp            # stride bytes

    movsd  .L0f(%rip), %xmm7
    movddup %xmm7, %xmm7    # xmm7 = [0.2, 0.2]

.Ltstep:
    mov %r12, %r8
    mov %r13, %r9
    call .Lpass

    mov %r13, %r8
    mov %r12, %r9
    call .Lpass

    dec %rbx
    jg .Ltstep

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
.Lret:
    ret

# r8 = src base, r9 = dst base
# Inputs: rbp = stride bytes, r15 = n, xmm7 = <0.2, 0.2>
# Clobbers: rax, rcx, rdx, rsi, rdi, r10, r11, r14, xmm0..xmm4
.Lpass:
    mov %r15, %rsi
    sub $2, %rsi             # rsi = row count = n-2
    jle .Lpass_done

    mov %r15, %rcx
    sub $2, %rcx             # rcx = col count = n-2
    jle .Lpass_done

    # Initial row pointers (row 1)
    lea 8(%r8), %r10         # top = &src[0][1]
    mov %r8, %r11
    add %rbp, %r11           # mid = &src[1][0]
    lea 8(%r8), %r14
    add %rbp, %r14
    add %rbp, %r14           # bot = &src[2][1]

    lea 8(%r9), %rdi
    add %rbp, %rdi           # dst = &dst[1][1]

.Lrow:
    mov %rcx, %rdx           # per-row column counter
    mov %rdx, %rax
    shr $1, %rax             # vector pair count
    jz .Lscalar

.Lvec:
    movupd  0(%r11), %xmm0
    movupd  8(%r11), %xmm1
    movupd 16(%r11), %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0

    movupd  0(%r10), %xmm3
    movupd  0(%r14), %xmm4
    addpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm0

    mulpd   %xmm7, %xmm0
    movupd  %xmm0, 0(%rdi)

    add $16, %r11
    add $16, %r10
    add $16, %r14
    add $16, %rdi

    dec %rax
    jg .Lvec

.Lscalar:
    mov %rdx, %rax
    and $1, %eax
    jz .Lrow_end

    movsd  0(%r11), %xmm0
    addsd  8(%r11), %xmm0
    addsd 16(%r11), %xmm0
    addsd  0(%r10), %xmm0
    addsd  0(%r14), %xmm0
    mulsd  %xmm7, %xmm0
    movsd  %xmm0, 0(%rdi)

    add $8, %r11
    add $8, %r10
    add $8, %r14
    add $8, %rdi

.Lrow_end:
    # Undo horizontal advance: total = (n-2)*8 bytes
    mov %rcx, %rax
    shl $3, %rax
    sub %rax, %r10
    sub %rax, %r11
    sub %rax, %r14
    sub %rax, %rdi

    add %rbp, %r10
    add %rbp, %r11
    add %rbp, %r14
    add %rbp, %rdi

    dec %rsi
    jg .Lrow

.Lpass_done:
    ret

.section .rodata
.L0f:
    .double 0.2
