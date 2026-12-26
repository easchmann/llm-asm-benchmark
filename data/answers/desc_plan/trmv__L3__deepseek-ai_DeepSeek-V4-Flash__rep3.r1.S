.globl trmv
.text

trmv:
    # Prologue: save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Arguments:
    #   rdi = n
    #   rsi = L
    #   rdx = x
    #   rcx = y

    # r12 = row stride in bytes = n * 8
    imulq $8, %rdi, %r12

    # rbx = i = 0
    xorl %ebx, %ebx

outer_loop:
    cmpq %rdi, %rbx
    jge done

    # r13 = pointer to current row: L + i * stride
    movq %rsi, %r13
    movq %rbx, %r14              # r14 = i
    imulq %r12, %r14             # r14 = i * stride
    addq %r14, %r13              # r13 = &L[i][0]

    # vector accumulator ymm1 = 0.0
    vxorps %ymm1, %ymm1, %ymm1

    # scalar accumulator xmm0 = 0.0
    xorpd %xmm0, %xmm0

    # j = 0, use r9 for j
    xorl %r9d, %r9d

    # vector loop condition: while (j + 3 <= i)
    movq %rbx, %rax
    subq $3, %rax
    cmpq %rax, %r9
    jg vector_done

vector_loop:
    # &L[i][j] = r13 + j*8
    movq %r13, %r11
    movq %r9, %r10
    shlq $3, %r10
    addq %r10, %r11
    vmovupd (%r11), %ymm2       # load 4 L values

    # &x[j] = rdx + j*8
    movq %rdx, %r11
    addq %r10, %r11
    vmovupd (%r11), %ymm3       # load 4 x values

    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $4, %r9

    # condition again
    movq %rbx, %rax
    subq $3, %rax
    cmpq %rax, %r9
    jle vector_loop

vector_done:
    # horizontal sum of ymm1 (4 doubles) into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1   # xmm1 = [a0+a2, a1+a3]
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm0   # scalar sum in xmm0

    # scalar tail: while (j <= i)
    cmpq %rbx, %r9
    jg scalar_done

scalar_loop:
    # compute offset = j*8
    movq %r9, %r10
    shlq $3, %r10

    # load L[i][j]
    movq %r13, %r11
    addq %r10, %r11
    movsd (%r11), %xmm1

    # load x[j]
    movq %rdx, %r11
    addq %r10, %r11
    movsd (%r11), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    cmpq %rbx, %r9
    jle scalar_loop

scalar_done:
    # store y[i]
    movq %rcx, %r11
    movq %rbx, %r10
    shlq $3, %r10
    addq %r10, %r11
    movsd %xmm0, (%r11)

    incq %rbx
    jmp outer_loop

done:
    # Epilogue
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
