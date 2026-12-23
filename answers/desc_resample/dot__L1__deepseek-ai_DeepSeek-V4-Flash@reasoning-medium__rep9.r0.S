# dot product: s = sum x[i]*y[i] for i=0..n-1
# System V ABI: rdi = n, rsi = x, rdx = y
# Returns double in xmm0
.text
.globl dot
dot:
    xorps %xmm0, %xmm0          # sum = 0
    mov %rdi, %rcx
    and $3, %rcx                # remainder = n % 4
    mov %rdi, %r8
    shr $2, %r8                 # number of 4-element groups
    test %r8, %r8
    jz  .Ltail

.Lloop4:
    movupd (%rsi), %xmm1
    movupd (%rdx), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movupd 16(%rsi), %xmm3
    movupd 16(%rdx), %xmm4
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm0
    add $32, %rsi
    add $32, %rdx
    dec %r8
    jnz .Lloop4

    # horizontal add within xmm0: xmm0 = [sum_even, sum_odd]
    movhlps %xmm0, %xmm1        # xmm1 = [sum_odd, 0]
    addsd %xmm1, %xmm0          # low double = sum_even + sum_odd

.Ltail:
    test %rcx, %rcx
    jz  .Ldone
.Ltailloop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Ltailloop

.Ldone:
    ret
