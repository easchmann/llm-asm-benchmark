/* call-id: 977292 */
.text
.globl trmv
.type trmv, @function
trmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl %r8d, %r8d          # i = 0
.Louter:
    cmpq %rdi, %r8
    jge .Ldone

    # compute i*n in r9
    movq %rdi, %r9
    imulq %r8, %r9          # r9 = i * n

    # row_ptr = L + i*n*8
    leaq (%rsi, %r9, 8), %r10  # r10 = row_ptr
    movq %rdx, %r11          # x_ptr = x

    # count = i+1
    leaq 1(%r8), %r12        # r12 = count
    xorl %r13d, %r13d        # j = 0 (processed count)

    vxorpd %ymm0, %ymm0, %ymm0  # sum vector = 0

    # check if count >= 4
    cmpq $4, %r12
    jl .Lremainder

.Lvector:
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    addq $32, %r10
    addq $32, %r11
    addq $4, %r13
    # rem = count - j
    movq %r12, %r14
    subq %r13, %r14
    cmpq $4, %r14
    jge .Lvector

.Lremainder:
    # reduce ymm0 sum to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # rem = count - j
    movq %r12, %r14
    subq %r13, %r14
    xorl %r15d, %r15d        # k = 0
    testq %r14, %r14
    jz .Lstore

.Lremloop:
    movsd (%r10), %xmm1
    mulsd (%r11), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r10
    addq $8, %r11
    incq %r15
    cmpq %r14, %r15
    jl .Lremloop

.Lstore:
    # store y[i] = sum
    movsd %xmm0, (%rcx, %r8, 8)
    incq %r8
    jmp .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
.size trmv, .-trmv
