    .text
    .globl heat3d
heat3d:
    # save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # save parameters
    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # compute n^2 and store in rbx
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx        # rbx = n*n

    # load constants 0.25 and 0.125
    movsd const25(%rip), %xmm7
    movsd const125(%rip), %xmm8

    # compute n-2 (interior limit)
    movq %r13, %rax
    subq $2, %rax
    movq %rax, %r11        # r11 = n-2

.Louter:
    # ------------------------------------------------------------------
    # Phase 1: B = 0.25*A + 0.125*(sum of 6 neighbours)
    # src = A (r14), dst = B (r15)
    # ------------------------------------------------------------------

    movq $1, %r8           # i = 1
.Li_loop1:
    cmpq %r11, %r8
    jg .Lend_i_loop1

    movq $1, %r9           # j = 1
.Lj_loop1:
    cmpq %r11, %r9
    jg .Lend_j_loop1

    movq $1, %r10          # k = 1
.Lk_loop1:
    cmpq %r11, %r10
    jg .Lend_k_loop1

    # compute idx = i*n^2 + j*n + k
    movq %r8, %rax
    imulq %rbx, %rax       # i*n^2
    movq %rax, %rdi
    movq %r9, %rax
    imulq %r13, %rax       # j*n
    addq %rdi, %rax
    addq %r10, %rax        # idx
    movq %rax, %rsi        # keep idx in rsi

    # load A[idx] : center
    movsd (%r14,%rsi,8), %xmm0

    # A[idx - n^2]
    movq %rsi, %rdi
    subq %rbx, %rdi
    movsd (%r14,%rdi,8), %xmm1

    # A[idx + n^2]
    leaq (%rsi,%rbx), %rdi
    movsd (%r14,%rdi,8), %xmm2

    # A[idx - n]
    movq %rsi, %rdi
    subq %r13, %rdi
    movsd (%r14,%rdi,8), %xmm3

    # A[idx + n]
    leaq (%rsi,%r13), %rdi
    movsd (%r14,%rdi,8), %xmm4

    # A[idx - 1]
    leaq -1(%rsi), %rdi
    movsd (%r14,%rdi,8), %xmm5

    # A[idx + 1]
    leaq 1(%rsi), %rdi
    movsd (%r14,%rdi,8), %xmm6

    # sum neighbours
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    # result = 0.25*center + 0.125*sum
    mulsd %xmm7, %xmm0
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0

    # store to B[idx]
    movsd %xmm0, (%r15,%rsi,8)

    incq %r10
    jmp .Lk_loop1
.Lend_k_loop1:
    incq %r9
    jmp .Lj_loop1
.Lend_j_loop1:
    incq %r8
    jmp .Li_loop1
.Lend_i_loop1:

    # ------------------------------------------------------------------
    # Phase 2: A = 0.25*B + 0.125*(sum of 6 neighbours)
    # src = B (r15), dst = A (r14)
    # ------------------------------------------------------------------

    movq $1, %r8           # i = 1
.Li_loop2:
    cmpq %r11, %r8
    jg .Lend_i_loop2

    movq $1, %r9           # j = 1
.Lj_loop2:
    cmpq %r11, %r9
    jg .Lend_j_loop2

    movq $1, %r10          # k = 1
.Lk_loop2:
    cmpq %r11, %r10
    jg .Lend_k_loop2

    # compute idx = i*n^2 + j*n + k
    movq %r8, %rax
    imulq %rbx, %rax       # i*n^2
    movq %rax, %rdi
    movq %r9, %rax
    imulq %r13, %rax       # j*n
    addq %rdi, %rax
    addq %r10, %rax        # idx
    movq %rax, %rsi

    # load B[idx] : center
    movsd (%r15,%rsi,8), %xmm0

    # B[idx - n^2]
    movq %rsi, %rdi
    subq %rbx, %rdi
    movsd (%r15,%rdi,8), %xmm1

    # B[idx + n^2]
    leaq (%rsi,%rbx), %rdi
    movsd (%r15,%rdi,8), %xmm2

    # B[idx - n]
    movq %rsi, %rdi
    subq %r13, %rdi
    movsd (%r15,%rdi,8), %xmm3

    # B[idx + n]
    leaq (%rsi,%r13), %rdi
    movsd (%r15,%rdi,8), %xmm4

    # B[idx - 1]
    leaq -1(%rsi), %rdi
    movsd (%r15,%rdi,8), %xmm5

    # B[idx + 1]
    leaq 1(%rsi), %rdi
    movsd (%r15,%rdi,8), %xmm6

    # sum neighbours
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    # result = 0.25*center + 0.125*sum
    mulsd %xmm7, %xmm0
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0

    # store to A[idx]
    movsd %xmm0, (%r14,%rsi,8)

    incq %r10
    jmp .Lk_loop2
.Lend_k_loop2:
    incq %r9
    jmp .Lj_loop2
.Lend_j_loop2:
    incq %r8
    jmp .Li_loop2
.Lend_i_loop2:

    # decrement tsteps and loop if needed
    decq %r12
    jnz .Louter

    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
const25:
    .double 0.25
const125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
