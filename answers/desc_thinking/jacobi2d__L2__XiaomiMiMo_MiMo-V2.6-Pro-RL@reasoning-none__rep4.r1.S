.globl jacobi2d
.text
jacobi2d:
    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    cmp $3, %rsi
    js .Lend
    test %rdi, %rdi
    jle .Lend

    mov %rdx, %r8                # r8 = A
    mov %rcx, %r9                # r9 = B
    mov %rsi, %rdx               # rdx = n
    mov %rdi, %r11               # r11 = tsteps

    shl $3, %rsi                 # rsi = 8n = stride
    lea -2(%rdx), %rsi           # placeholder overwritten below
    # recompute
    mov %rdx, %rsi
    shl $3, %rsi                 # rsi = 8n

    lea -2(%rdx), %r10d          # r10 = n-2 rows per pass

    mov %r11, %rbx               # rbx = tsteps
    push %rbx

.Ltstep:
    mov %r8, %rdi                # pass 1: dst=B, src=A
    mov %r9, %rsi
    mov %r8, %rdx
    mov %r9, %rcx
    call .Lpass

    mov %r9, %rdi                # pass 2: dst=A, src=B
    mov %r8, %rsi
    mov %r9, %rdx
    mov %r8, %rcx
    call .Lpass

    dec %rbx
    jg .Ltstep

    pop %rbx
.Lend:
    ret

# rdi=src rows start(=src+stride), rsi=src+2*stride (unused scratch)
# rdx=src row0, rcx=dst row0
# Actually convention below:
#  rdi = top row ptr increments (starts at src+0)
# We'll use this clear convention:
#  r8=src, r9=dst, rdx=n, rsi=8n, r10=n-2 rows, r11=tsteps saved, rbx=tsteps
# Pass uses r8/r9 swapped externally; just set rdi=src, rsi=dst here.
#
# Final convention:
#  pass called with rdi=src, rsi=dst
#  rdx=n, rsi^=... let's just recompute inside.

.Lpass:
    # rdi = src, rsi = dst
    push %r12
    push %r13
    push %r14

    mov %rdi, %r12               # r12 = src
    mov %rsi, %r13               # r13 = dst

    # stride = 8*n
    mov %rdx, %r14               # r14 = n
    shl $3, %r14                 # r14 = 8n

    # col count
    mov %rdx, %rax
    sub $2, %rax                 # rax = n-2
    mov %rax, %r11
    shr $2, %r11                 # r11 = 4-chunk count
    and $3, %eax                 # eax = remainder (0..3)

    movq .L0fwh(%rip), %xmm5
    movddup %xmm5, %xmm5         # xmm5 = 0.2

    # row pointers
    # r12 -> row i-1 (top)   starting at row 0
    # rdi -> row i   (mid)   = r12 + stride
    # r8  -> row i+1 (bot)   = r12 + 2*stride
    # r14 = stride
    lea (%r12, %r14), %rdi       # rdi = mid row ptr
    lea (%r12, %r14, 2), %r8     # r8 = bot row ptr

    mov %r10d, %ecx              # row counter
    test %ecx, %ecx
    jle .Lpass_done

.Lrow:
    # cursors: r9=top(r12), rdi=mid, r8=bot, r11=dst(row, col0)+8
    lea 8(%r13), %r11            # write ptr start
    mov %r12, %r9                # top ptr
    # chunk count
    mov %rdx, %rsi
    sub $2, %rsi
    shr $2, %rsi                 # rsi = chunks
    test %rsi, %rsi
    jz .Lscalar_only

.Lvloop:
    # top contribution
    movupd 8(%r9), %xmm0
    movupd 24(%r9), %xmm1
    movupd 0(%r9), %xmm2
    movupd 16(%r9), %xmm3
    movupd 32(%r9), %xmm4

    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm3, %xmm1
    addpd %xmm4, %xmm1

    # mid contribution
    movupd 8(%rdi), %xmm2
    movupd 24(%rdi), %xmm3
    movupd 0(%rdi), %xmm4
    movupd 16(%rdi), %xmm6
    movupd 32(%rdi), %xmm7

    addpd %xmm4, %xmm2
    addpd %xmm6, %xmm2
    addpd %xmm6, %xmm3
    addpd %xmm7, %xmm3

    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm1

    # bot contribution
    movupd 8(%r8), %xmm2
    movupd 24(%r8), %xmm3
    movupd 0(%r8), %xmm4
    movupd 16(%r8), %xmm6
    movupd 32(%r8), %xmm7

    addpd %xmm4, %xmm2
    addpd %xmm6, %xmm2
    addpd %xmm6, %xmm3
    addpd %xmm7, %xmm3

    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm1

    mulpd %xmm5, %xmm0
    mulpd %xmm5, %xmm1

    movupd %xmm0, (%r11)
    movupd %xmm1, 16(%r11)

    addq $32, %r9
    addq $32, %rdi
    addq $32, %r8
    addq $32, %r11
    dec %rsi
    jg .Lvloop

.Lscalar_only:
    # remainder
    mov %rdx, %rsi
    sub $2, %rsi
    and $3, %esi
    jz .Lrow_done

.Lscalar_loop:
    movsd 8(%r9), %xmm0
    addsd 0(%r9), %xmm0
    addsd 16(%r9), %xmm0

    addsd 8(%rdi), %xmm0
    addsd 0(%rdi), %xmm0
    addsd 16(%rdi), %xmm0

    addsd 8(%r8), %xmm0
    addsd 0(%r8), %xmm0
    addsd 16(%r8), %xmm0

    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r11)

    addq $8, %r9
    addq $8, %rdi
    addq $8, %r8
    addq $8, %r11
    dec %rsi
    jg .Lscalar_loop

.Lrow_done:
    add %r14, %r12
    add %r14, %rdi
    add %r14, %r8
    add %r14, %r13
    dec %ecx
    jg .Lrow

.Lpass_done:
    pop %r14
    pop %r13
    pop %r12
    ret

.section .rodata
.L0fwh:
    .double 0.2
