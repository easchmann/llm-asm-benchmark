    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq %rbp
    movq  %rsp, %rbp

    movq %rdi, %r8      # r8 = n
    movq %rsi, %r9      # r9 = L
    movq %rdx, %r10     # r10 = x
    movq %rcx, %r11     # r11 = y

    xorq %r12, %r12     # i = 0

.Lrow_loop:
    cmpq %r8, %r12
    jge .Ldone

    xorq %r13, %r13     # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

.Lcol_loop:
    cmpq %r12, %r13
    jg .Lnext_row

    # compute offset i*n + j
    movq %r12, %rax
    imulq %r8, %rax
    addq %r13, %rax

    # L[i*n + j]
    vmovsd (%r9,%rax,8), %xmm1

    # x[j]
    vmovsd (%r10,%r13,8), %xmm2

    # accumulate
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r13
    jmp .Lcol_loop

.Lnext_row:
    vmovsd %xmm0, (%r11,%r12,8)   # y[i] = sum
    incq %r12
    jmp .Lrow_loop

.Ldone:
    xorq %rax, %rax
    popq %rbp
    ret
    .size trmv, .-trmv
