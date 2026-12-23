.globl syrk
    .text
syrk:
    pushq %rbx
    vzeroupper

    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save m rounded down to multiple of 4 in rbx
    movq %rsi, %rbx
    andq $-4, %rbx           # rbx = m & ~3

    # r9 = current row of C
    movq %rdx, %r9

    # r8 = current row i of A
    movq %rcx, %r8

    xorl %edx, %edx          # i = 0

.Lrow_i:
    cmpq %rdi, %rdx
    jge .Ldone

    # r11 = j = 0
    xorl %r11d, %r11d

    # r10 = row j of A, start at A
    movq %rcx, %r10

.Lcol_j:
    cmpq %rdx, %r11          # j <= i
    jg .Lnext_i

    # compute dot product of A[i][*] and A[j][*]
    vxorpd %ymm2, %ymm2, %ymm2

    # vector part over k step 4
    xorl %eax, %eax          # k = 0

    cmpq %rbx, %rsi
    cmovb %rsi, %rax         # if m < rbx, use m instead

    # k loop vector part
.Lvec:
    cmpq %rbx, %rax
    jae .Lvec_end

    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    jmp .Lvec

.Lvec_end:
    # reduce ymm2 to scalar in xmm2
    vhaddpd %ymm2, %ymm2, %ymm3
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovsd %xmm3, %xmm2       # xmm2 low 64-bit holds the dot product part (approx)

    # scalar tail
.Lscalar:
    cmpq %rsi, %rax
    jge .Ldone_dot

    movsd (%r8,%rax,8), %xmm3
    mulsd (%r10,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    incq %rax
    jmp .Lscalar

.Ldone_dot:
    # C[i][j] = beta * C[i][j] + alpha * dot
    movsd (%r9,%r11,8), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%r11,8)

    incq %r11
    addq %rsi, %r10           # move to next row of A for j
    jmp .Lcol_j

.Lnext_i:
    incq %rdx
    addq %rsi, %r8            # advance row i pointer
    addq %rdi, %r9            # advance C row pointer
    jmp .Lrow_i

.Ldone:
    vzeroupper
    popq %rbx
    ret
