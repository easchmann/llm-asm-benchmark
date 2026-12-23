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
    mov %rdx, %r14           # r14 = x2
    mov %rcx, %r15           # r15 = y_1
    mov %r8,  %rbx           # rbx = y_2
    # r9  = A (kept)

    # r10 = n * 8 = row stride in bytes
    mov %r12, %r10
    shl $3, %r10

    # =======================================================
    # Part 1: x1[i] += sum_j  A[i*n + j] * y_1[j]
    #   Dot-product each row of A with y_1.
    # =======================================================
    test %r12, %r12
    jle .Lp1_done

    xor %r11, %r11           # i = 0
    mov %r9, %rsi            # rsi = &A[i*n]

.Lp1_outer:
    cmp %r12, %r11
    jge .Lp1_done

    # reset accumulators
    vxorpd %ymm0, %ymm0, %ymm0     # vec acc0
    vxorpd %ymm1, %ymm1, %ymm1     # vec acc1
    vxorpd %ymm6, %ymm6, %ymm6     # scalar tail acc (low 64 bits)

    xor %rcx, %rcx                 # j = 0

.Lp1_inner:
    mov %r12, %rdx
    sub %rcx, %rdx                 # rdx = n - j
    cmp $8, %rdx
    jl .Lp1_tail

    # Process 8 elements (two 4-wide chunks)
    vmovupd   (%rsi, %rcx, 8), %ymm2    # A[i*n + j..j+3]
    vmovupd 32(%rsi, %rcx, 8), %ymm3    # A[i*n + j+4..j+7]
    vmovupd   (%r15, %rcx, 8), %ymm4    # y_1[j..j+3]
    vmovupd 32(%r15, %rcx, 8), %ymm5    # y_1[j+4..j+7]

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
    vaddsd   %xmm4, %xmm6, %xmm6        # accumulate scalar tail
    inc %rcx
    jmp .Lp1_tail

.Lp1_reduce:
    # total = sum(ymm0 lanes) + sum(ymm1 lanes) + xmm6[0]
    vaddpd %ymm1, %ymm0, %ymm0         # ymm0 = a0, a1, a2, a3
    vextractf128 $1, %ymm0, %xmm1      # xmm1 = a2, a3
    vaddpd %xmm1, %xmm0, %xmm0         # xmm0 = (a0+a2), (a1+a3)
    vpermilpd $1, %xmm0, %xmm1         # xmm1 = (a1+a3), (a0+a2)
    vaddsd %xmm1, %xmm0, %xmm0         # xmm0[0] = a0+a1+a2+a3
    vaddsd %xmm6, %xmm0, %xmm0         # + tail

    # x1[i] += total
    vaddsd (%r13, %r11, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r13, %r11, 8)

    add %r10, %rsi                     # next row of A
    inc %r11
    jmp .Lp1_outer

.Lp1_done:

    # =======================================================
    # Part 2: x2[j] += sum_i  A[i*n + j] * y_2[i]
    #   Equivalent: for each row i, do the rank-1 update
    #     x2[:] += y_2[i] * A[i, :]
    #   so we can vectorize over j (contiguous in x2 and A[i,:]).
    # =======================================================
    test %r12, %r12
    jle .Lp2_done

    xor %r11, %r11                    # i = 0
    mov %r9, %rsi                     # rsi = &A[i*n]

.Lp2_outer:
    cmp %r12, %r11
    jge .Lp2_done

    # broadcast y_2[i] to all 4 lanes of ymm3
    vbroadcastsd (%rbx, %r11, 8), %ymm3

    xor %rcx, %rcx                    # j = 0

.Lp2_inner:
    mov %r12, %rdx
    sub %rcx, %rdx
    cmp $8, %rdx
    jl .Lp2_tail

    # Process 8 elements
    vmovupd   (%rsi, %rcx, 8), %ymm0  # A[i*n + j..j+3]
    vmovupd 32(%rsi, %rcx, 8), %ymm1  # A[i*n + j+4..j+7]
    vmovupd   (%r14, %rcx, 8), %ymm2  # x2[j..j+3]
    vmovupd 32(%r14, %rcx, 8), %ymm4  # x2[j+4..j+7]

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

    vmovsd   (%rsi, %rcx, 8), %xmm0  # A[i*n+j]
    vmulsd   %xmm3, %xmm0, %xmm0     # * y_val
    vaddsd   %xmm0, (%r14, %rcx, 8), %xmm0
    vmovsd   %xmm0, (%r14, %rcx, 8)

    inc %rcx
    jmp .Lp2_tail

.Lp2_row_next:
    add %r10, %rsi                   # next row of A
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
