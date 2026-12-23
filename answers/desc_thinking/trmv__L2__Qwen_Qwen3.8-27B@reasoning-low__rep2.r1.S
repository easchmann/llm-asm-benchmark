	.globl trmv
	.type trmv, @function
trmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12       # r12 = L
    mov %rdx, %r13       # r13 = x
    mov %rcx, %r14       # r14 = y

    xor %r15, %r15       # i = 0
    xor %rax, %rax       # rax = 0 (byte offset of current row in L)

.L_outer:
    # y[i] = dot(L_row_i[0..i], x[0..i])
    lea 1(%r15), %rcx      # rcx = i + 1 (dot product length)
    mov %rcx, %r11            # r11 = length (saved for remainder)
    shr $2, %rcx              # rcx = number of 4-double groups
    and $3, %r11              # r11 = remainder (0..3)

    mov %r13, %r9             # r9 = pointer into x
    lea (%r12, %rax), %r8     # r8 = pointer into L (row start)

    vpxor %ymm0, %ymm0, %ymm0

    # AVX2 main loop: 4 doubles per iteration
.L_inner_main:
    vmovupd (%r8), %ymm2
    vmulpd  (%r9), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add $32, %r8
    add $32, %r9
    dec %rcx
    jnz .L_inner_main

    # Horizontal sum: ymm0 = [s0, s1, s2, s3] -> scalar sum
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3], xmm0 = [s0, s1]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [s0+s2, s1+s3]
    vshufpd $1, %xmm0, %xmm1        # xmm1 = [s1+s3, s0+s2]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 low = s0+s1+s2+s3

    # Scalar remainder (0 to 3 elements)
.L_inner_rem:
    vmovsd (%r8), %xmm1          # xmm1 = L[i][j]
    vmulsd (%r9), %xmm1, %xmm1   # xmm1 = L[i][j] * x[j]
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0 += L[i][j] * x[j]
    add $8, %r8
    add $8, %r9
    dec %r11
    jnz .L_inner_rem

    # Store result
    movsd %xmm0, (%r14)
    add $8, %r14

    # Advance to next row: offset += n * 8
    lea (%rax, %rbx, 8), %rax
    inc %r15
    cmp %r15, %rbx
    jb .L_outer

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
	.size trmv, .-trmv
