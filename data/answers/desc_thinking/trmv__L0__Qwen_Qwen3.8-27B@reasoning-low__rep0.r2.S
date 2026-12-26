.text
.globl trmv
.type trmv, @function

trmv:
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    movq   %rdi, %r12     # r12 = n
    movq   %rsi, %r13     # r13 = L
    movq   %rdx, %r14     # r14 = x
    movq   %rcx, %r15     # r15 = y

    movq   %r12, %r8
    shlq   $3, %r8        # r8 = n * 8 (row stride in bytes)

    movq   %r13, %r9     # r9 = current L row pointer
    xorl   %eax, %eax    # i = 0

.Louter:
    cmpq   %r12, %rax
    jae    .Ldone

    leaq   1(%rax), %rcx   # rcx = i + 1 (dot-product length)

    movq   %rcx, %r10
    shrq   $2, %r10        # r10 = number of 4-element AVX groups

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    vxorpd %xmm1, %xmm1, %xmm1   # scalar tail accumulator = 0

    movq   %r9, %r11      # r11 = L element pointer
    movq   %r14, %rdx     # rdx = x element pointer

.Lavx:
    testq  %r10, %r10
    je     .Ltail
    vmovupd (%r11), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq   $32, %r11
    addq   $32, %rdx
    decq   %r10
    jmp    .Lavx

.Ltail:
    movq   %rcx, %r10
    andq   $3, %r10       # r10 = remaining scalar elements (0..3)

.Ltail_loop:
    testq  %r10, %r10
    je     .Lsum
    vmovsd (%r11), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq   $8, %r11
    addq   $8, %rdx
    decq   %r10
    jmp    .Ltail_loop

.Lsum:
    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [c, d]
    vaddpd       %xmm2, %xmm0, %xmm0       # xmm0 = [a+c, b+d]
    movhlps      %xmm0, %xmm2       # xmm2 = [b+d, b+d]
    vaddsd       %xmm2, %xmm0, %xmm0       # xmm0 = [a+b+c+d, b+d]
    vaddsd       %xmm1, %xmm0, %xmm0       # add scalar tail

    # Store result to y[i]
    movq   %rax, %r10
    shlq   $3, %r10
    vmovsd %xmm0, (%r15, %r10)

    # Advance to next row
    addq   %r8, %r9
    incq   %rax
    jmp    .Louter

.Ldone:
    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    ret

.size trmv, .-trmv
