    .text
    .globl mvt
    .type mvt, @function
mvt:
    # SysV args:
    #   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = x1
    mov %rdx, %r14           # rdx was x2; keep it in r14
    mov %rcx, %r15           # r15 = y_1
    mov %r8,  %rbx           # rbx = y_2
    # r9  = A (kept)

    # r10 = n * 8 = row stride in bytes
    mov %r12, %r10
    shl $3, %r10

    # n < 8? then do scalar path for part 1 as well (still vectorized-correct) — just use the generic code below.

    # =======================================================
    # Part 1: x1[i] += sum_j  A[i*n + j] * y_1[j]
    # =======================================================
    test %r12, %r12
    jle .Lp1_done

    xor %r11, %r11           # i = 0
    mov %r9, %rsi            # rsi = &A[i*n]

.Lp1_outer:
    cmp %r12, %r11
    jge .Lp1_done

    # reset accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %xmm6, %xmm6, %xmm6   # scalar tail acc

    xor %rcx, %rcx             # j = 0

.Lp1_inner:
    mov %r12, %rdx
    sub %rcx, %rdx             # rdx = n - j
    cmp $8, %rdx
    jl .Lp1_tail

    vmovupd   (%rsi, %rcx, 8), %ymm2
    vmovupd 32(%rsi, %rcx, 8), %ymm3
    vmovupd   (%r15, %rcx, 8), %ymm4
    vmovupd 32(%r15, %rcx, 8), %ymm5

    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    add $8, %rcx
    jmp .Lp1_inner

.Lp1_tail:
    cmp %r12, %rcx
    jge .Lp1_reduce
    vmovsd   (%rsi, %rcx, 8), %xmm4
    vmulsd   (%r15, %rcx, 8), %xmm4, %xmm4
    vaddsd   %xmm4, %xmm6, %xmm6
    inc %rcx
    jmp .Lp1_tail

.Lp1_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm6, %xmm0, %xmm0

    vaddsd (%r13, %r11, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r13, %r11, 8)

    add %r10, %rsi
    inc %r11
    jmp .Lp1_outer

.Lp1_done:

    # =======================================================
    # Part 2: x2[j] += sum_i  A[i*n + j] * y_2[i]
    # =======================================================
    test %r12, %r12
    jle .Lp2_done

    xor %r11, %r11
    mov %r9, %rsi

.Lp2_outer:
    cmp %r12, %r11
    jge .Lp2_done

    vbroadcastsd (%rbx, %r11, 8), %ymm3

    xor %rcx, %rcx

.Lp2_inner:
    mov %r12, %rdx
    sub %rcx, %rdx
    cmp $8, %rdx
    jl .Lp2_tail

    vmovupd   (%rsi, %rcx, 8), %ymm0
    vmovupd 32(%rsi, %rcx, 8), %ymm1
    vmovupd   (%r14, %rcx, 8), %ymm2
    vmovupd 32(%r14, %rcx, 8), %ymm4

    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm4, %ymm4

    vmovupd %ymm2,   (%r14, %rcx, 8)
    vmovupd %ymm4, 32(%r14, %rcx, 8)

    add $8, %rcx
    jmp .Lp2_inner

.Lp2_tail:
    cmp %r12, %rcx
    jge .Lp2_row_next

    vmovsd   (%rsi, %rcx, 8), %xmm0
    vmulsd   %xmm3, %xmm0, %xmm0
    vaddsd   (%r14, %rcx, 8), %xmm0, %xmm0
    vmovsd   %xmm0, (%r14, %rcx, 8)

    inc %rcx
    jmp .Lp2_tail

.Lp2_row_next:
    add %r10, %rsi
    inc %r11
    jmp .Lp2_outer

.Lp2_done:
    vzeroupper

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .note.GNU-stack, "", @progbits
