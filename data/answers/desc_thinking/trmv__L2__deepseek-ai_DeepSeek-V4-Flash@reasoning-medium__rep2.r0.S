.text
.globl trmv
trmv:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = L, rdx = x, rcx = y
    movq %rdi, %r12          # r12 = n
    leaq (,%rdi,8), %r13     # r13 = n * 8 (bytes per row)
    movq %rsi, %r10          # r10 = row_ptr = L (for i=0)
    xorl %r8d, %r8d          # i = 0

.Louter:
    cmpq %r12, %r8
    jge .Ldone

    leaq 1(%r8), %r11        # r11 = i+1 = number of elements in row i
    movq %r11, %r14
    shrq $2, %r14            # r14 = floor((i+1)/4) = number of full 4‑element chunks
    movq %r11, %r15
    andq $3, %r15            # r15 = (i+1) % 4 = tail count

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorl %r9d, %r9d          # j = 0

    testq %r14, %r14
    jz .Ltail

.Lvec_loop:
    vmovupd (%r10,%r9,8), %ymm1   # L_row[j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2   # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1    # ymm1 = L * x
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    addq $4, %r9
    decq %r14
    jnz .Lvec_loop

.Ltail:
    testq %r15, %r15
    jz .Lreduce

.Ltail_loop:
    vmovsd (%r10,%r9,8), %xmm1    # L_row[j]
    vmovsd (%rdx,%r9,8), %xmm2    # x[j]
    vmulsd %xmm2, %xmm1, %xmm1    # L_row[j] * x[j]
    vaddsd %xmm1, %xmm0, %xmm0    # accumulate into low lane of ymm0
    incq %r9
    decq %r15
    jnz .Ltail_loop

.Lreduce:
    # Reduce ymm0 to a scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0[0] = sum

    leaq (%rcx,%r8,8), %rax       # address of y[i]
    vmovsd %xmm0, (%rax)          # store result

    addq %r13, %r10               # row_ptr += n*8
    incq %r8
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
