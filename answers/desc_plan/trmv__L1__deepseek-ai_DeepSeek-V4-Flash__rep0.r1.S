.globl trmv
.text

trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # L base
    movq %rdx, %r12          # x base
    movq %rcx, %r13          # y base

    movq %rbp, %r14
    shlq $3, %r14            # row_stride = n * 8

    xorq %r8, %r8            # i = 0

.outer_loop:
    cmpq %rbp, %r8
    jge .done

    # row pointer = L + i*row_stride
    movq %rbx, %r9
    movq %r8, %r10
    imulq %r14, %r10         # i*row_stride
    addq %r10, %r9           # r9 = L + i*row_stride

    leaq 1(%r8), %rcx        # length = i + 1
    xorq %r15, %r15          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # vector loop while j+3 < length  (i.e., j+3 <= i)
    movq %rcx, %rdx
    subq $3, %rdx
    jle .skip_vec

.vec_loop:
    vmovupd (%r12,%r15,8), %ymm1
    vmovupd (%r9,%r15,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r15
    cmpq %rdx, %r15
    jle .vec_loop

.skip_vec:
    # horizontal reduction: ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

.tail_loop:
    cmpq %rcx, %r15
    jge .store

    movsd (%r12,%r15,8), %xmm1
    movsd (%r9,%r15,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r15
    jmp .tail_loop

.store:
    movsd %xmm0, (%r13,%r8,8)

    incq %r8
    jmp .outer_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
