.text
.globl trmm
.type trmm,@function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movq %rdx, %r10         # A
    movq %rcx, %r11         # B

    vbroadcastsd %xmm0, %ymm1   # alpha broadcast (ymm1), xmm1 low lane usable too

    xorq %rbx, %rbx          # i = 0

.row_loop:
    cmpq %r8, %rbx
    jge .done

    # row_ptr_i = B + i*n*8
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r12   # r12 = &B[i][0]

    xorq %r13, %r13            # j = 0

.col_loop_avx:
    movq %r9, %rax
    subq %r13, %rax
    cmpq $4, %rax
    jl .col_loop_tail_prep

    vmovupd (%r12,%r13,8), %ymm2    # accumulator = B[i][j..j+3]

    leaq 1(%rbx), %r14
.k_loop_avx:
    cmpq %r8, %r14
    jge .k_loop_avx_done

    movq %r14, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    vmovsd (%r10,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    movq %r14, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r15
    vmovupd (%r15,%r13,8), %ymm4

    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    incq %r14
    jmp .k_loop_avx

.k_loop_avx_done:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r13,8)

    addq $4, %r13
    jmp .col_loop_avx

.col_loop_tail_prep:
    cmpq %r9, %r13
    jge .row_next

.col_loop_tail:
    vmovsd (%r12,%r13,8), %xmm2

    leaq 1(%rbx), %r14
.k_loop_tail:
    cmpq %r8, %r14
    jge .k_loop_tail_done

    movq %r14, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    vmovsd (%r10,%rax,8), %xmm3

    movq %r14, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r15
    vmovsd (%r15,%r13,8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    incq %r14
    jmp .k_loop_tail

.k_loop_tail_done:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%r13,8)

    incq %r13
    cmpq %r9, %r13
    jl .col_loop_tail

.row_next:
    incq %rbx
    jmp .row_loop

.done:
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
