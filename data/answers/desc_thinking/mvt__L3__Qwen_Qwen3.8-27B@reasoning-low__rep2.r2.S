    .globl mvt
    .type mvt, @function

    .text
    .p2align 4

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r15        # r15 = x1
    mov %rdx, %r13        # r13 = x2
    mov %rcx, %r12        # r12 = y_1
    mov %r9, %r14         # r14 = A

    # row stride = n * 8
    mov %rbx, %r11
    shl $3, %r11

    mov %r14, %rax        # rax = current row pointer
    xor %r10d, %r10d     # i = 0
    mov %rbx, %rcx        # outer loop counter

.Louter:
    dec %rcx
    js .Ldone

    # Load and broadcast y_2[i]
    vmovsd (%r8, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # Zero x1 dot-product accumulator
    vxorpd %ymm2, %ymm2, %ymm2

    # Inner loop over columns (4 at a time)
    mov %rbx, %rdx
    xor %rsi, %rsi

.Linner:
    cmp $4, %rdx
    jl .Linner_tail
    sub $4, %rdx

    vmovupd (%r12, %rsi), %ymm3       # y_1[j..j+3]
    vmovupd (%rax, %rsi), %ymm4        # A[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5        # y_1 * row
    vaddpd  %ymm5, %ymm2, %ymm2        # x1_acc += y_1 * row
    vmulpd  %ymm1, %ymm4, %ymm5        # y_2[i] * row
    vmovupd (%r13, %rsi), %ymm6        # x2[j..j+3]
    vaddpd  %ymm6, %ymm5, %ymm5        # x2 += y_2[i] * row
    vmovupd %ymm5, (%r13, %rsi)        # store x2

    add $32, %rsi
    jmp .Linner

.Linner_tail:
    test %rdx, %rdx
    jz .Linner_done
    vmovsd (%r12, %rsi), %xmm3
    vmovsd (%rax, %rsi), %xmm4
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    vmulsd %xmm0, %xmm4, %xmm5
    vaddsd (%r13, %rsi), %xmm5, %xmm5
    vmovsd %xmm5, (%r13, %rsi)
    add $8, %rsi
    dec %rdx
    jmp .Linner_tail

.Linner_done:
    # Horizontal sum of ymm2 (4 doubles)
    vextractf128 $1, %ymm2, %xmm3     # xmm3 = upper half [d2, d3]
    vaddpd %xmm2, %xmm3, %xmm2       # xmm2 = [d0+d2, d1+d3]
    vpshufd $1, %xmm2, %xmm3        # xmm3 = [d1+d3, d0+d2]
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = [total, total]

    # x1[i] += dot product
    vaddsd (%r15, %r10, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r15, %r10, 8)

    # Advance to next row
    add %r11, %rax
    inc %r10
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
